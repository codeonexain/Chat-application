package httpapi

import (
	"encoding/base64"
	"encoding/json"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/service"
)

type discoverBody struct {
	EmailHashes []string `json:"email_hashes"`
}

type directBody struct {
	UserID string `json:"user_id"`
}

type sendBody struct {
	ClientMessageID  string   `json:"client_message_id"`
	Body             string   `json:"body"`
	EnvelopeB64      string   `json:"envelope"`
	ReplyToID        *string  `json:"reply_to_id"`
	MediaID          *string  `json:"media_id"`
	MessageType      string   `json:"message_type"`
	ViewOnce         bool     `json:"view_once"`
	MentionedUserIDs []string `json:"mentioned_user_ids"`
	LinkPreviewID    *string  `json:"link_preview_id"`
}

type editBody struct {
	Body string `json:"body"`
}

type readBody struct {
	Seq int64 `json:"seq"`
}

type reactBody struct {
	Emoji string `json:"emoji"`
	Add   *bool  `json:"add"`
}

type syncBody struct {
	Since map[string]int64 `json:"since"`
	Limit int              `json:"limit"`
}

func handleDiscover(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req discoverBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		matches, err := chat.Discover(r.Context(), UserID(r.Context()), req.EmailHashes)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"matches": matches})
	}
}

func handleCreateDirect(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req directBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.UserID == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := chat.EnsureDirect(r.Context(), UserID(r.Context()), req.UserID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, c)
	}
}

func handleListConversations(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		archived := r.URL.Query().Get("archived") == "1" || r.URL.Query().Get("archived") == "true"
		list, err := chat.ListConversationsOpt(r.Context(), UserID(r.Context()), archived)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"conversations": list})
	}
}

func handleListMessages(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id := chi.URLParam(r, "id")
		after, _ := strconv.ParseInt(r.URL.Query().Get("after_seq"), 10, 64)
		limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
		q := r.URL.Query().Get("q")
		msgs, err := chat.ListMessagesQuery(r.Context(), UserID(r.Context()), id, after, limit, q)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"messages": msgs})
	}
}

func handleSendMessage(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id := chi.URLParam(r, "id")
		var req sendBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		var envelope []byte
		if req.EnvelopeB64 != "" {
			raw, err := base64.StdEncoding.DecodeString(req.EnvelopeB64)
			if err != nil {
				writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
				return
			}
			envelope = raw
		}
		msg, err := chat.Send(r.Context(), service.SendInput{
			ConversationID:   id,
			SenderID:         UserID(r.Context()),
			SenderDeviceID:   DeviceID(r.Context()),
			ClientMessageID:  req.ClientMessageID,
			Body:             req.Body,
			Envelope:         envelope,
			ReplyToID:        req.ReplyToID,
			MediaID:          req.MediaID,
			MessageType:      req.MessageType,
			ViewOnce:         req.ViewOnce,
			MentionedUserIDs: req.MentionedUserIDs,
			LinkPreviewID:    req.LinkPreviewID,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}

func handleEditMessage(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req editBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := chat.Edit(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), req.Body)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, msg)
	}
}

func handleDeleteMessage(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		scope := r.URL.Query().Get("scope")
		if scope == "" {
			scope = "everyone"
		}
		msg, err := chat.DeleteMessage(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), scope)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		if scope == "me" {
			writeJSON(w, http.StatusOK, map[string]string{"status": "hidden", "id": msg.ID})
			return
		}
		writeJSON(w, http.StatusOK, msg)
	}
}

func handleDelivered(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := chat.MarkDelivered(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "delivered"})
	}
}

func handleRead(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req readBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := chat.MarkRead(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Seq); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "read"})
	}
}

func handleMarkUnread(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := chat.MarkUnread(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "unread"})
	}
}

func handleSearchMessages(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query().Get("q")
		limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
		hits, err := chat.SearchMessages(r.Context(), UserID(r.Context()), q, limit)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"results": hits})
	}
}

func handleReact(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req reactBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		add := true
		if req.Add != nil {
			add = *req.Add
		}
		if err := chat.React(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), req.Emoji, add); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleSync(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req syncBody
		_ = json.NewDecoder(r.Body).Decode(&req)
		if req.Since == nil {
			req.Since = map[string]int64{}
		}
		out, err := chat.Sync(r.Context(), UserID(r.Context()), req.Since, req.Limit)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, out)
	}
}

