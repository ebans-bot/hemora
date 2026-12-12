// Package client est le client Hémora écrit en Go.
//
// Il porte toute la communication avec le serveur :
//
//   - une connexion TCP ou TLS persistante par appareil ;
//   - des trames préfixées par leur longueur (4 octets big-endian) ;
//   - des requêtes corrélées à leur réponse par identifiant ;
//   - les événements poussés par le serveur ;
//   - un battement de cœur toutes les 25 s et une reconnexion automatique.
//
// L'interface graphique ne fait qu'afficher l'état de ce client.
package client

import (
	"context"
	"crypto/tls"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"strconv"
	"sync"
	"time"

	"hemora/shared/protocol"
)

// State décrit l'état de la connexion, comme le client le montre à l'écran.
type State string

const (
	StateDisconnected State = "disconnected"
	StateConnecting   State = "connecting"
	StateConnected    State = "connected"
	StateReconnecting State = "reconnecting"
)

const (
	// HeartbeatInterval est la période du message ping (docs/protocole.md).
	HeartbeatInterval = 25 * time.Second
	// RequestTimeout borne l'attente d'une réponse.
	RequestTimeout = 20 * time.Second
	// DialTimeout borne l'ouverture de la connexion.
	DialTimeout = 8 * time.Second
	// WriteTimeout borne l'écriture d'une trame.
	WriteTimeout = 10 * time.Second
)

// Options décrit la cible de la connexion.
type Options struct {
	Host                string
	Port                int
	TLS                 bool
	AllowBadCertificate bool
}

// Address rend « hôte:port » pour net.Dial.
func (o Options) Address() string {
	return net.JoinHostPort(o.Host, strconv.Itoa(o.Port))
}

// StateChange est publié à chaque changement d'état.
type StateChange struct {
	State State
	// Reconnected vaut true après une reconnexion automatique : la session
	// doit alors être renouvelée avec auth_token.
	Reconnected bool
}

// Event est un message envoyé par le serveur sans requête du client.
type Event struct {
	Name string
	Data json.RawMessage
}

// CallError est une erreur du serveur ou du transport.
type CallError struct {
	Code    string
	Message string
}

func (e *CallError) Error() string { return e.Message }

// Codes d'erreur locaux, alignés sur ceux du client Dart.
const (
	CodeOffline = "offline"
	CodeTimeout = "timeout"
)

// Client tient la connexion et la session avec le serveur Hémora.
type Client struct {
	mu    sync.Mutex
	write sync.Mutex

	opt     Options
	conn    net.Conn
	seq     int
	pending map[string]chan *protocol.Envelope

	state         State
	manual        bool
	everConnected bool
	supervising   bool
	closed        bool

	lost   chan struct{}
	done   chan struct{}
	events chan Event
	states chan StateChange
}

// New crée un client arrêté.
func New(opt Options) *Client {
	return &Client{
		opt:     opt,
		pending: make(map[string]chan *protocol.Envelope),
		state:   StateDisconnected,
		lost:    make(chan struct{}, 1),
		done:    make(chan struct{}),
		events:  make(chan Event, 512),
		states:  make(chan StateChange, 64),
	}
}

// Events rend le flux des événements serveur.
func (c *Client) Events() <-chan Event { return c.events }

// States rend le flux des changements d'état.
func (c *Client) States() <-chan StateChange { return c.states }

// State rend l'état courant.
func (c *Client) State() State {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.state
}

// Connected indique si la connexion est ouverte.
func (c *Client) Connected() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.conn != nil
}

// Configure change la cible ; à appeler avant Connect.
func (c *Client) Configure(opt Options) {
	c.mu.Lock()
	c.opt = opt
	c.mu.Unlock()
}

// Options rend la cible courante.
func (c *Client) Options() Options {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.opt
}

// Connect ouvre la connexion. Sans effet si elle est déjà ouverte.
func (c *Client) Connect(ctx context.Context) error {
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		return errors.New("client fermé")
	}
	if c.conn != nil {
		c.mu.Unlock()
		return nil
	}
	c.manual = false
	c.mu.Unlock()

	c.emitState(StateConnecting, false)
	conn, err := c.dial(ctx)
	if err != nil {
		c.emitState(StateDisconnected, false)
		return &CallError{CodeOffline, fmt.Sprintf(
			"Serveur injoignable sur %s. Vérifiez que le serveur Hémora est démarré.",
			c.Options().Address())}
	}

	c.mu.Lock()
	c.conn = conn
	reconnected := c.everConnected
	c.everConnected = true
	startSupervisor := !c.supervising
	c.supervising = true
	c.mu.Unlock()

	c.emitState(StateConnected, reconnected)
	go c.readLoop(conn)
	go c.heartbeat(conn)
	if startSupervisor {
		go c.supervise()
	}
	return nil
}

// Request envoie un message et attend la réponse portant le même identifiant.
func (c *Client) Request(ctx context.Context, typ string, data json.RawMessage) (json.RawMessage, error) {
	c.mu.Lock()
	conn := c.conn
	if conn == nil {
		c.mu.Unlock()
		return nil, &CallError{CodeOffline,
			"Connexion au serveur interrompue. Vérifiez que le serveur Hémora est démarré."}
	}
	c.seq++
	id := fmt.Sprintf("cli-%d", c.seq)
	ch := make(chan *protocol.Envelope, 1)
	c.pending[id] = ch
	c.mu.Unlock()

	env := &protocol.Envelope{Version: protocol.Version, ID: id, Type: typ, Data: data}

	c.write.Lock()
	_ = conn.SetWriteDeadline(time.Now().Add(WriteTimeout))
	err := protocol.WriteFrame(conn, env)
	c.write.Unlock()
	if err != nil {
		c.forget(id)
		return nil, &CallError{CodeOffline, "Impossible d’envoyer le message."}
	}

	timer := time.NewTimer(RequestTimeout)
	defer timer.Stop()

	select {
	case resp := <-ch:
		if resp == nil {
			return nil, &CallError{CodeOffline,
				"Connexion perdue. Une reconnexion automatique est en cours."}
		}
		if resp.OK != nil && !*resp.OK {
			code, message := "internal", "Erreur inattendue du serveur."
			if resp.Error != nil {
				if resp.Error.Code != "" {
					code = resp.Error.Code
				}
				if resp.Error.Message != "" {
					message = resp.Error.Message
				}
			}
			return nil, &CallError{code, message}
		}
		return resp.Data, nil
	case <-timer.C:
		c.forget(id)
		return nil, &CallError{CodeTimeout,
			"Le serveur ne répond pas. Vérifiez votre connexion puis réessayez."}
	case <-ctx.Done():
		c.forget(id)
		return nil, &CallError{CodeTimeout,
			"Le serveur ne répond pas. Vérifiez votre connexion puis réessayez."}
	}
}

// Disconnect ferme la connexion et empêche toute reconnexion.
func (c *Client) Disconnect() {
	c.mu.Lock()
	c.manual = true
	conn := c.conn
	c.conn = nil
	c.mu.Unlock()

	if conn != nil {
		_ = conn.Close()
	}
	c.failPending("Connexion fermée.")
	c.emitState(StateDisconnected, false)
}

// Close arrête définitivement le client.
func (c *Client) Close() {
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		return
	}
	c.closed = true
	c.manual = true
	conn := c.conn
	c.conn = nil
	c.mu.Unlock()

	close(c.done)
	if conn != nil {
		_ = conn.Close()
	}
	c.failPending("Connexion fermée.")
}

func (c *Client) dial(ctx context.Context) (net.Conn, error) {
	opt := c.Options()
	dialer := &net.Dialer{Timeout: DialTimeout}
	if !opt.TLS {
		return dialer.DialContext(ctx, "tcp", opt.Address())
	}
	cfg := &tls.Config{
		ServerName:         opt.Host,
		MinVersion:         tls.VersionTLS12,
		InsecureSkipVerify: opt.AllowBadCertificate, // certificat auto-signé en démonstration
	}
	td := &tls.Dialer{NetDialer: dialer, Config: cfg}
	return td.DialContext(ctx, "tcp", opt.Address())
}

func (c *Client) readLoop(conn net.Conn) {
	for {
		env, err := protocol.ReadFrame(conn)
		if err != nil {
			c.connectionLost(conn)
			return
		}
		c.dispatch(env)
	}
}

func (c *Client) dispatch(env *protocol.Envelope) {
	if env.Event != "" {
		select {
		case c.events <- Event{Name: env.Event, Data: env.Data}:
		default:
			// Interface plus lente que le serveur : l'état se recharge par
			// les messages de lecture, le temps réel n'est pas la seule source.
		}
		return
	}
	if env.ID == "" {
		return
	}
	c.mu.Lock()
	ch := c.pending[env.ID]
	delete(c.pending, env.ID)
	c.mu.Unlock()
	if ch != nil {
		ch <- env
	}
}

func (c *Client) heartbeat(conn net.Conn) {
	ticker := time.NewTicker(HeartbeatInterval)
	defer ticker.Stop()
	for {
		select {
		case <-ticker.C:
			c.mu.Lock()
			current := c.conn
			c.mu.Unlock()
			if current != conn {
				return
			}
			ctx, cancel := context.WithTimeout(context.Background(), RequestTimeout)
			_, _ = c.Request(ctx, "ping", nil)
			cancel()
		case <-c.done:
			return
		}
	}
}

func (c *Client) connectionLost(conn net.Conn) {
	c.mu.Lock()
	if c.conn != conn {
		c.mu.Unlock()
		return
	}
	c.conn = nil
	manual := c.manual
	c.mu.Unlock()

	_ = conn.Close()
	c.failPending("Connexion perdue. Une reconnexion automatique est en cours.")
	c.emitState(StateDisconnected, false)
	if manual {
		return
	}
	select {
	case c.lost <- struct{}{}:
	default:
	}
}

func (c *Client) supervise() {
	for {
		select {
		case <-c.done:
			return
		case <-c.lost:
		}

		if c.stoppedForGood() {
			return
		}
		attempt := 0
		for {
			attempt++
			delay := time.Duration(1<<uint(minInt(attempt-1, 4))) * time.Second
			if delay > 30*time.Second {
				delay = 30 * time.Second
			}
			c.emitState(StateReconnecting, false)
			select {
			case <-c.done:
				return
			case <-time.After(delay):
			}
			if c.stoppedForGood() {
				return
			}

			conn, err := c.dial(context.Background())
			if err != nil {
				continue
			}
			c.mu.Lock()
			c.conn = conn
			c.mu.Unlock()

			c.emitState(StateConnected, true)
			go c.readLoop(conn)
			go c.heartbeat(conn)
			break
		}
	}
}

func (c *Client) stoppedForGood() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.manual || c.closed
}

func (c *Client) forget(id string) {
	c.mu.Lock()
	delete(c.pending, id)
	c.mu.Unlock()
}

func (c *Client) failPending(message string) {
	c.mu.Lock()
	pending := c.pending
	c.pending = make(map[string]chan *protocol.Envelope)
	c.mu.Unlock()

	for _, ch := range pending {
		select {
		case ch <- nil:
		default:
		}
	}
	_ = message
}

func (c *Client) emitState(state State, reconnected bool) {
	c.mu.Lock()
	changed := c.state != state
	c.state = state
	c.mu.Unlock()

	if !changed && !reconnected {
		return
	}
	select {
	case c.states <- StateChange{State: state, Reconnected: reconnected}:
	default:
	}
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}
