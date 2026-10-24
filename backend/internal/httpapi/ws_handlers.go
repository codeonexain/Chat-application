package httpapi

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"time"

	"github.com/google/uuid"
	"github.com/gorilla/websocket"
	"github.com/relay/chat/internal/platform/apperr"
	"github.com/relay/chat/internal/platform/wsticket"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/service"
)

func handleIssueWSTicket(tickets *wsticket.Store) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id, exp, err := tickets.Issue(UserID(r.Context()), DeviceID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), apperr.Internal(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"ticket":     id,
			"expires_at": exp,
		})
	}
}

func handleWebSocket(
	tickets *wsticket.Store,
	hub *realtime.Hub,
	presence *realtime.PresenceStore,
	chat *service.ChatService,
	calls *service.StatusCallService,
	allowOrigin string,
	logger *slog.Logger,
	healthReg interface{ Draining() bool },
) http.HandlerFunc {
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
		if healthReg != nil && healthReg.Draining() {
			writeError(w, r, logger, apperr.Unavailable("service draining"))
			return
		}
		ticket := r.URL.Query().Get("ticket")
		userID, deviceID, ok := tickets.Consume(ticket)
		if !ok {
			writeError(w, r, logger, apperr.Unauthorized("invalid or expired ws ticket"))
			return
		}
		if !hub.CanAccept(userID) {
			writeError(w, r, logger, apperr.RateLimited("too many connections"))
			return
		}

		conn, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			logger.Error("ws upgrade", "err", err)
			return
		}

		client := &realtime.Client{
			ID:     uuid.NewString(),
			UserID: userID,
			Send:   make(chan []byte, 64),
		}
		hub.Register(client)
		if presence != nil {
			_ = presence.SetOnline(r.Context(), userID)
		}
		chat.BroadcastPresence(r.Context(), userID, true)

		go wsWritePump(conn, client)
		wsReadPump(conn, hub, presence, chat, calls, client, deviceID, logger)
	}
}

type wsIncoming struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload"`
}

func wsReadPump(
	conn *websocket.Conn,
	hub *realtime.Hub,
	presence *realtime.PresenceStore,
	chat *service.ChatService,
	calls *service.StatusCallService,
	client *realtime.Client,
	deviceID string,
	logger *slog.Logger,
) {
	defer func() {
		hub.Unregister(client)
		chat.TouchPresence(context.Background(), client.UserID)
		chat.BroadcastPresence(context.Background(), client.UserID, false)
		_ = conn.Close()
	}()
	_ = conn.SetReadDeadline(time.Now().Add(90 * time.Second))
	conn.SetPongHandler(func(string) error {
		_ = conn.SetReadDeadline(time.Now().Add(90 * time.Second))
		if presence != nil {
			_ = presence.Heartbeat(context.Background(), client.UserID)
		}
		return nil
	})

	for {
		_, raw, err := conn.ReadMessage()
		if err != nil {
			break
		}
		if presence != nil {
			_ = presence.Heartbeat(context.Background(), client.UserID)
		}
		var in wsIncoming
		if err := json.Unmarshal(raw, &in); err != nil {
			continue
		}
		ctx := context.Background()
		switch in.Type {
		case "message.send":
			var p struct {
				ConversationID   string   `json:"conversation_id"`
				ClientMessageID  string   `json:"client_message_id"`
				Body             string   `json:"body"`
				ReplyToID        *string  `json:"reply_to_id"`
				MentionedUserIDs []string `json:"mentioned_user_ids"`
			}
			if err := json.Unmarshal(in.Payload, &p); err != nil {
				continue
			}
			msg, err := chat.Send(ctx, service.SendInput{
				ConversationID: p.ConversationID, SenderID: client.UserID, SenderDeviceID: deviceID,
				ClientMessageID: p.ClientMessageID, Body: p.Body, ReplyToID: p.ReplyToID,
				MentionedUserIDs: p.MentionedUserIDs,
			})
			ackType := "message.ack"
			payload, _ := json.Marshal(msg)
			if err != nil {
				ackType = "message.error"
				payload, _ = json.Marshal(map[string]string{"error": err.Error()})
			}
			data, _ := json.Marshal(realtime.Envelope{Type: ackType, Payload: payload})
			select {
			case client.Send <- data:
			default:
			}
		case "receipt.delivered":
			var p struct {
				MessageID string `json:"message_id"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_ = chat.MarkDelivered(ctx, client.UserID, p.MessageID)
		case "receipt.read":
			var p struct {
				ConversationID string `json:"conversation_id"`
				Seq            int64  `json:"seq"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_ = chat.MarkRead(ctx, client.UserID, p.ConversationID, p.Seq)
		case "typing.start":
			var p struct {
				ConversationID string `json:"conversation_id"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_ = chat.TypingSet(ctx, client.UserID, p.ConversationID, true)
		case "typing.stop":
			var p struct {
				ConversationID string `json:"conversation_id"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_ = chat.TypingSet(ctx, client.UserID, p.ConversationID, false)
		case "message.edit":
			var p struct {
				MessageID string `json:"message_id"`
				Body      string `json:"body"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_, _ = chat.Edit(ctx, client.UserID, p.MessageID, p.Body)
		case "message.delete":
			var p struct {
				MessageID string `json:"message_id"`
				Scope     string `json:"scope"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_, _ = chat.DeleteMessage(ctx, client.UserID, p.MessageID, p.Scope)
		case "reaction.add", "reaction.remove":
			var p struct {
				MessageID string `json:"message_id"`
				Emoji     string `json:"emoji"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			_ = chat.React(ctx, client.UserID, p.MessageID, p.Emoji, in.Type == "reaction.add")
		case "presence.ping":
			chat.TouchPresence(ctx, client.UserID)
			if presence != nil {
				_ = presence.Heartbeat(ctx, client.UserID)
			}
		case "call.ice":
			var p struct {
				CallID    string `json:"call_id"`
				Candidate string `json:"candidate"`
			}
			_ = json.Unmarshal(in.Payload, &p)
			if calls != nil && p.CallID != "" && p.Candidate != "" {
				_ = calls.TrickleICE(ctx, client.UserID, p.CallID, p.Candidate)
			}
		default:
			logger.Debug("unknown ws event", "type", in.Type)
		}
	}
}

func wsWritePump(conn *websocket.Conn, client *realtime.Client) {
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
