package realtime

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"

	"github.com/redis/go-redis/v9"
)

// Envelope is the wire format for websocket messages.
type Envelope struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload,omitempty"`
}

// Client is a single websocket connection owned by a user.
type Client struct {
	ID     string
	UserID string
	Send   chan []byte
}

const DefaultMaxConnsPerUser = 5

// Hub tracks live connections and fan-out.
type Hub struct {
	mu              sync.RWMutex
	clients         map[string]*Client            // clientID -> client
	byUser          map[string]map[string]*Client // userID -> clientID -> client
	register        chan *Client
	unregister      chan *Client
	broadcast       chan targeted
	stop            chan struct{}
	stopOnce        sync.Once
	rdb             *redis.Client
	maxConnsPerUser int
}

type targeted struct {
	userIDs []string
	data    []byte
}

func NewHub() *Hub {
	return &Hub{
		clients:         make(map[string]*Client),
		byUser:          make(map[string]map[string]*Client),
		register:        make(chan *Client),
		unregister:      make(chan *Client),
		broadcast:       make(chan targeted, 256),
		stop:            make(chan struct{}),
		maxConnsPerUser: DefaultMaxConnsPerUser,
	}
}

func (h *Hub) SetMaxConnsPerUser(n int) {
	if n < 1 {
		n = DefaultMaxConnsPerUser
	}
	h.mu.Lock()
	h.maxConnsPerUser = n
	h.mu.Unlock()
}

// ConnCount returns live websocket connections.
func (h *Hub) ConnCount() int {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.clients)
}

// CanAccept reports whether userID may open another socket (soft limit).
func (h *Hub) CanAccept(userID string) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.byUser[userID]) < h.maxConnsPerUser
}

func (h *Hub) Run() {
	for {
		select {
		case <-h.stop:
			return
		case c := <-h.register:
			h.mu.Lock()
			h.clients[c.ID] = c
			if h.byUser[c.UserID] == nil {
				h.byUser[c.UserID] = make(map[string]*Client)
			}
			h.byUser[c.UserID][c.ID] = c
			h.mu.Unlock()
			slog.Info("ws client registered", "client_id", c.ID, "user_id", c.UserID)

		case c := <-h.unregister:
			h.mu.Lock()
			if _, ok := h.clients[c.ID]; ok {
				delete(h.clients, c.ID)
				delete(h.byUser[c.UserID], c.ID)
				if len(h.byUser[c.UserID]) == 0 {
					delete(h.byUser, c.UserID)
				}
				close(c.Send)
			}
			h.mu.Unlock()
			slog.Info("ws client unregistered", "client_id", c.ID, "user_id", c.UserID)

		case msg := <-h.broadcast:
			h.mu.RLock()
			for _, userID := range msg.userIDs {
				for _, c := range h.byUser[userID] {
					select {
					case c.Send <- msg.data:
					default:
						slog.Warn("ws send buffer full", "client_id", c.ID)
					}
				}
			}
			h.mu.RUnlock()
		}
	}
}

// Stop ends Run. Safe to call multiple times.
func (h *Hub) Stop() {
	h.stopOnce.Do(func() { close(h.stop) })
}

func (h *Hub) Register(c *Client)   { h.register <- c }
func (h *Hub) Unregister(c *Client) { h.unregister <- c }

func (h *Hub) IsOnline(userID string) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.byUser[userID]) > 0
}

func (h *Hub) SendToUsers(userIDs []string, env Envelope) error {
	data, err := json.Marshal(env)
	if err != nil {
		return err
	}
	h.broadcast <- targeted{userIDs: userIDs, data: data}
	h.mu.RLock()
	rdb := h.rdb
	h.mu.RUnlock()
	if rdb != nil {
		_ = PublishFanout(context.Background(), rdb, userIDs, data)
	}
	return nil
}

// DeliverLocal injects already-marshaled bytes to local connections (cross-node fan-out).
func (h *Hub) DeliverLocal(userIDs []string, data []byte) {
	h.broadcast <- targeted{userIDs: userIDs, data: data}
}
