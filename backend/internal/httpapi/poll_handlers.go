package httpapi

import (
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/relay/chat/internal/service"
)

func handleCreatePoll(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ClientMessageID string   `json:"client_message_id"`
			Question        string   `json:"question"`
			Options         []string `json:"options"`
			Multi           bool     `json:"multi"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := chat.CreatePoll(r.Context(), service.PollInput{
			ConversationID:  chi.URLParam(r, "id"),
			SenderID:        UserID(r.Context()),
			SenderDeviceID:  DeviceID(r.Context()),
			ClientMessageID: req.ClientMessageID,
			Question:        req.Question,
			Options:         req.Options,
			Multi:           req.Multi,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}

func handleVotePoll(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			OptionID string `json:"option_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.OptionID == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := chat.VotePoll(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), req.OptionID); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok", "id": uuid.NewString()})
	}
}
