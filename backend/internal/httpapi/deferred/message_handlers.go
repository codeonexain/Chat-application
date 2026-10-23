//go:build ignore

package deferred

import (
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/service"
)

type sendMessageRequest struct {
	SenderID      string   `json:"sender_id"`
	Body          string   `json:"body"`
	NotifyUserIDs []string `json:"notify_user_ids"`
}

func handleListMessages(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id := chi.URLParam(r, "id")
		msgs, err := chat.ListMessages(r.Context(), id)
		if err != nil {
			writeError(w, http.StatusInternalServerError, "failed to list messages")
			return
		}
		writeJSON(w, http.StatusOK, msgs)
	}
}

func handleSendMessage(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id := chi.URLParam(r, "id")
		var req sendMessageRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, http.StatusBadRequest, "invalid json")
			return
		}
		if req.SenderID == "" || req.Body == "" {
			writeError(w, http.StatusBadRequest, "sender_id and body are required")
			return
		}
		msg, err := chat.SendMessage(r.Context(), id, req.SenderID, req.Body, req.NotifyUserIDs)
		if err != nil {
			writeError(w, http.StatusInternalServerError, "failed to send message")
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}


