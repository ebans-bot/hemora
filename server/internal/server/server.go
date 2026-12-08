// Package server exposes the Hémora TCP API: one TLS connection per client,
// length-prefixed JSON messages and server-initiated events.
package server

import (
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"sync"
	"time"

	"hemora/server/internal/api"
	"hemora/server/internal/auth"
	"hemora/server/internal/engine"
	"hemora/server/internal/hub"
	"hemora/server/internal/model"
	"hemora/server/internal/notify"
	"hemora/server/internal/protocol"
	"hemora/server/internal/store"
)

// Config holds the runtime options of the TCP server.
type Config struct {
	Addr        string
	DevMode     bool
	IdleTimeout time.Duration
}

// Server wires the store, the hub, the alert engine and the TCP listener.
type Server struct {
	cfg     Config
	db      *store.DB
	hub     *hub.Hub
	otp     *auth.OTPStore
	channel notify.Channel
	engine  *engine.Engine
	log     *slog.Logger

	listener net.Listener
	secure   bool
	mu       sync.Mutex
	conns    map[*conn]struct{}
	closing  bool
}

func New(cfg Config, db *store.DB, h *hub.Hub, otp *auth.OTPStore, channel notify.Channel, eng *engine.Engine, log *slog.Logger) *Server {
	if cfg.IdleTimeout <= 0 {
		cfg.IdleTimeout = 90 * time.Second
	}
	if log == nil {
		log = slog.Default()
	}
	return &Server{cfg: cfg, db: db, hub: h, otp: otp, channel: channel, engine: eng, log: log, conns: map[*conn]struct{}{}}
}

// ListenAndServe opens the TCP (or TLS) listener and accepts clients.
func (s *Server) ListenAndServe(ctx context.Context, tlsConfig *tls.Config) error {
	ln, err := net.Listen("tcp", s.cfg.Addr)
	if err != nil {
		return err
	}
	if tlsConfig != nil {
		ln = tls.NewListener(ln, tlsConfig)
		s.secure = true
	}
	return s.Serve(ctx, ln)
}

// Serve accepts connections on ln until ctx is cancelled.
func (s *Server) Serve(ctx context.Context, ln net.Listener) error {
	s.listener = ln
	s.log.Info("serveur Hémora à l'écoute", "addr", ln.Addr().String(), "tls", s.secure)
	go func() {
		<-ctx.Done()
		s.Close()
	}()
	for {
		raw, err := ln.Accept()
		if err != nil {
			if ctx.Err() != nil || errors.Is(err, net.ErrClosed) {
				return nil
			}
			s.log.Warn("acceptation d'une connexion", "err", err)
			continue
		}
		go s.handleConn(ctx, raw)
	}
}

// Close stops the listener and disconnects every client.
func (s *Server) Close() {
	s.mu.Lock()
	s.closing = true
	conns := make([]*conn, 0, len(s.conns))
	for c := range s.conns {
		conns = append(conns, c)
	}
	s.mu.Unlock()
	if s.listener != nil {
		_ = s.listener.Close()
	}
	for _, c := range conns {
		c.close()
	}
}

// ---------- one client connection ----------

type conn struct {
	srv  *Server
	raw  net.Conn
	peer string

	writeMu sync.Mutex
	closed  chan struct{}
	once    sync.Once

	authed bool
	user   model.User
	token  string
	hc     *hub.Client

	closeAfterWrite bool
}

func (s *Server) handleConn(ctx context.Context, raw net.Conn) {
	c := &conn{srv: s, raw: raw, peer: raw.RemoteAddr().String(), closed: make(chan struct{})}
	s.mu.Lock()
	if s.closing {
		s.mu.Unlock()
		_ = raw.Close()
		return
	}
	s.conns[c] = struct{}{}
	s.mu.Unlock()
	defer func() {
		c.close()
		s.mu.Lock()
		delete(s.conns, c)
		s.mu.Unlock()
		s.log.Debug("connexion fermée", "peer", c.peer, "user", c.user.ID)
	}()

	s.log.Debug("connexion ouverte", "peer", c.peer)
	for {
		select {
		case <-ctx.Done():
			return
		default:
		}
		_ = raw.SetReadDeadline(time.Now().Add(s.cfg.IdleTimeout))
		env, err := protocol.ReadFrame(raw)
		if err != nil {
			if !errors.Is(err, net.ErrClosed) {
				s.log.Debug("lecture", "peer", c.peer, "err", err)
			}
			return
		}
		if env.Version != 0 && env.Version > protocol.Version {
			_ = c.write(protocol.NewError(env.ID, protocol.CodeUnsupported, "version de protocole non supportée"))
			continue
		}
		resp := c.handle(env)
		if resp != nil {
			if err := c.write(resp); err != nil {
				return
			}
		}
		if c.closeAfterWrite {
			return
		}
	}
}

func (c *conn) handle(env *protocol.Envelope) *protocol.Envelope {
	if env.Type == "" {
		return protocol.NewError(env.ID, protocol.CodeBadRequest, "type de message manquant")
	}
	if env.Type == "ping" {
		return protocol.NewResponse(env.ID, map[string]any{
			"time": time.Now().UTC(), "version": protocol.Version, "online": c.srv.hub.Count(),
		})
	}
	if !c.authed {
		switch env.Type {
		case "auth_request_code":
			return c.srv.handleRequestCode(c, env)
		case "auth_verify_code":
			return c.srv.handleVerifyCode(c, env)
		case "auth_token":
			return c.srv.handleTokenAuth(c, env)
		case "auth_logout":
			return protocol.NewResponse(env.ID, api.Empty{})
		default:
			return protocol.NewError(env.ID, protocol.CodeUnauthorized, "authentifiez-vous d'abord")
		}
	}
	return c.srv.dispatch(c, env)
}

func (c *conn) bind(u model.User, token string) {
	c.authed = true
	c.user = u
	c.token = token
	hc := hub.NewClient(auth.NewID("cx_"), u.ID, u.Role, u.Phone)
	c.hc = hc
	c.srv.hub.Register(hc)
	go c.writePump()
	c.srv.log.Info("utilisateur connecté", "user", u.ID, "role", u.Role, "peer", c.peer)
}

func (c *conn) writePump() {
	for {
		select {
		case env := <-c.hc.Out():
			if err := c.write(env); err != nil {
				c.close()
				return
			}
		case <-c.hc.Done():
			return
		case <-c.closed:
			return
		}
	}
}

func (c *conn) write(env *protocol.Envelope) error {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	_ = c.raw.SetWriteDeadline(time.Now().Add(15 * time.Second))
	return protocol.WriteFrame(c.raw, env)
}

func (c *conn) close() {
	c.once.Do(func() {
		close(c.closed)
		if c.hc != nil {
			c.srv.hub.Unregister(c.hc)
			c.hc.Close()
		}
		_ = c.raw.Close()
	})
}

// ---------- helpers shared by handlers ----------

// decode unmarshals the envelope payload. A nil error envelope means OK.
func decode[T any](env *protocol.Envelope) (T, *protocol.Envelope) {
	var out T
	if len(env.Data) == 0 {
		if err := env.Decode(&out); err != nil {
			// Empty structs are valid with an empty payload.
			var zero T
			return zero, nil
		}
	}
	if err := env.Decode(&out); err != nil {
		return out, protocol.NewError(env.ID, protocol.CodeBadRequest, "données invalides: "+err.Error())
	}
	return out, nil
}

func (c *conn) forbid(id, msg string) *protocol.Envelope {
	return protocol.NewError(id, protocol.CodeForbidden, msg)
}

func (c *conn) bad(id, msg string) *protocol.Envelope {
	return protocol.NewError(id, protocol.CodeBadRequest, msg)
}

func (c *conn) internal(id string, err error) *protocol.Envelope {
	c.srv.log.Error("erreur interne", "type", c.user.Role, "err", err)
	return protocol.NewError(id, protocol.CodeInternal, "erreur interne du serveur")
}

// staffHospital returns the centre of the connected staff account.
func (c *conn) staffHospital() (model.Hospital, bool) {
	return c.srv.db.HospitalOfStaff(c.user.ID)
}

func (c *conn) requireStaff(env *protocol.Envelope) (model.Hospital, *protocol.Envelope) {
	if c.user.Role != model.RoleHospital {
		return model.Hospital{}, c.forbid(env.ID, "réservé au personnel hospitalier")
	}
	h, ok := c.staffHospital()
	if !ok {
		return model.Hospital{}, protocol.NewError(env.ID, protocol.CodeForbidden, "compte non rattaché à un hôpital")
	}
	return h, nil
}

func (c *conn) requireRole(env *protocol.Envelope, roles ...string) *protocol.Envelope {
	for _, r := range roles {
		if c.user.Role == r {
			return nil
		}
	}
	return c.forbid(env.ID, "rôle non autorisé pour cette action")
}

func strErr(err error) string {
	if err == nil {
		return ""
	}
	return err.Error()
}

// errNotFoundEnvelope maps a store error to a protocol error.
func (c *conn) storeError(id string, err error) *protocol.Envelope {
	switch {
	case errors.Is(err, store.ErrNotFound):
		return protocol.NewError(id, protocol.CodeNotFound, "élément introuvable")
	case errors.Is(err, store.ErrConflict):
		return protocol.NewError(id, protocol.CodeConflict, "conflit de données")
	case errors.Is(err, store.ErrInvalidState):
		return protocol.NewError(id, protocol.CodeConflict, "action impossible dans l'état actuel")
	default:
		return c.internal(id, err)
	}
}

func notImplemented(env *protocol.Envelope, name string) *protocol.Envelope {
	return protocol.NewError(env.ID, protocol.CodeUnsupported, fmt.Sprintf("%s n'est pas encore disponible", name))
}
