//go:build ignore

package deferred

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"github.com/google/uuid"
	"github.com/gorilla/websocket"
	"github.com/relay/chat/internal/realtime"
)

func handleWebSocket(hub *realtime.Hub, presence *realtime.PresenceStore, allowOrigin string) http.HandlerFunc {
	upgrader := websocket.Upgrader{
		ReadBufferSize:  1024,
		WriteBufferSize: 1024,
		CheckOrigin: func(r *http.Request) bool {
			if allowOrigin == "*" || allowOrigin == "" {
				return true
			}
			return r.Header.Get("Origin") == allowOrigin
		},
	}

	return func(w http.ResponseWriter, r *http.Request) {
		userID := r.URL.Query().Get("user_id")
		if userID == "" {
			writeError(w, http.StatusBadRequest, "user_id query param required")
			return
		}

		conn, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			slog.Error("websocket upgrade failed", "err", err)
			return
		}

		client := &realtime.Client{
			ID:     uuid.NewString(),
			UserID: userID,
			Send:   make(chan []byte, 64),
		}
		hub.Register(client)
		_ = presence.SetOnline(r.Context(), userID)

		go writePump(conn, client)
		readPump(conn, hub, presence, client)
	}
}

func readPump(conn *websocket.Conn, hub *realtime.Hub, presence *realtime.PresenceStore, client *realtime.Client) {
	defer func() {
		hub.Unregister(client)
		_ = conn.Close()
	}()

	_ = conn.SetReadDeadline(time.Now().Add(60 * time.Second))
	conn.SetPongHandler(func(string) error {
		_ = conn.SetReadDeadline(time.Now().Add(60 * time.Second))
		_ = presence.Heartbeat(context.Background(), client.UserID)
		return nil
	})

	for {
		_, _, err := conn.ReadMessage()
		if err != nil {
			break
		}
		_ = presence.Heartbeat(context.Background(), client.UserID)
	}
}

func writePump(conn *websocket.Conn, client *realtime.Client) {
	ticker := time.NewTicker(30 * time.Second)
	defer func() {
		ticker.Stop()
		_ = conn.Close()
	}()

	for {
		select {
		case msg, ok := <-client.Send:
			_ = conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if !ok {
				_ = conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				return
			}
		case <-ticker.C:
			_ = conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if err := conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}


