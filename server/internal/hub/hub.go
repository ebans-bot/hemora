// Package hub keeps the live TCP connections and routes server-initiated
// events (stock updates, alerts, courier positions…) to the right users.
package hub

import (
	"sync"

	"hemora/server/internal/protocol"
)

// Client is one connected device. Writes go through a bounded queue so a slow
// phone can never block the whole server.
type Client struct {
	ID     string
	UserID string
	Role   string
	Phone  string

	out    chan *protocol.Envelope
	closed chan struct{}
	once   sync.Once
}

func NewClient(id, userID, role, phone string) *Client {
	return &Client{
		ID:     id,
		UserID: userID,
		Role:   role,
		Phone:  phone,
		out:    make(chan *protocol.Envelope, 64),
		closed: make(chan struct{}),
	}
}

// Send queues an envelope. It returns false when the queue is full or the
// client is gone; the caller may then close the connection.
func (c *Client) Send(env *protocol.Envelope) bool {
	select {
	case <-c.closed:
		return false
	default:
	}
	select {
	case c.out <- env:
		return true
	case <-c.closed:
		return false
	default:
		// Slow consumer: drop the connection rather than block the server.
		c.Close()
		return false
	}
}

func (c *Client) Out() <-chan *protocol.Envelope { return c.out }
func (c *Client) Done() <-chan struct{}          { return c.closed }

func (c *Client) Close() {
	c.once.Do(func() { close(c.closed) })
}

// Hub is a concurrency-safe registry of connected clients.
type Hub struct {
	mu      sync.RWMutex
	clients map[string]map[*Client]struct{}
}

func New() *Hub {
	return &Hub{clients: make(map[string]map[*Client]struct{})}
}

func (h *Hub) Register(c *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()
	set, ok := h.clients[c.UserID]
	if !ok {
		set = make(map[*Client]struct{})
		h.clients[c.UserID] = set
	}
	set[c] = struct{}{}
}

func (h *Hub) Unregister(c *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()
	set, ok := h.clients[c.UserID]
	if !ok {
		return
	}
	delete(set, c)
	if len(set) == 0 {
		delete(h.clients, c.UserID)
	}
}

// SendUser delivers an event to every device of one user.
func (h *Hub) SendUser(userID string, env *protocol.Envelope) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	for c := range h.clients[userID] {
		c.Send(env)
	}
}

// SendUsers delivers to a list of user ids, ignoring duplicates.
func (h *Hub) SendUsers(userIDs []string, env *protocol.Envelope) {
	seen := make(map[string]struct{}, len(userIDs))
	for _, id := range userIDs {
		if _, ok := seen[id]; ok {
			continue
		}
		seen[id] = struct{}{}
		h.SendUser(id, env)
	}
}

// SendRole broadcasts to every connected user with the given role.
func (h *Hub) SendRole(role string, env *protocol.Envelope) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	for _, set := range h.clients {
		for c := range set {
			if c.Role == role {
				c.Send(env)
			}
		}
	}
}

// Online reports whether a user has at least one device connected.
func (h *Hub) Online(userID string) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.clients[userID]) > 0
}

// Count returns the number of connected devices.
func (h *Hub) Count() int {
	h.mu.RLock()
	defer h.mu.RUnlock()
	n := 0
	for _, set := range h.clients {
		n += len(set)
	}
	return n
}
