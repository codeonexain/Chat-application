package httpapi

import (
	"encoding/json"
	"net/http"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/service"
)

func handleListCreate(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Name             string   `json:"name"`
			ConversationIDs  []string `json:"conversation_ids"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		list, err := svc.CreateList(r.Context(), UserID(r.Context()), req.Name, req.ConversationIDs)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, list)
	}
}

func handleLists(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.Lists(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"lists": list})
	}
}

func handleListGet(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ids, err := svc.ListConversations(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"conversation_ids": ids})
	}
}

func handleListDelete(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.DeleteList(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleScheduleMessage(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string    `json:"conversation_id"`
			Body           string    `json:"body"`
			RunAt          time.Time `json:"run_at"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		m, err := svc.ScheduleMessage(r.Context(), UserID(r.Context()), req.ConversationID, req.Body, req.RunAt)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, m)
	}
}

func handleScheduledMessages(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListScheduledMessages(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"scheduled": list})
	}
}

func handleCancelScheduledMessage(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.CancelScheduledMessage(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleScheduleCall(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string    `json:"conversation_id"`
			Kind           string    `json:"kind"`
			RunAt          time.Time `json:"run_at"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := svc.ScheduleCall(r.Context(), UserID(r.Context()), req.ConversationID, req.Kind, req.RunAt)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleScheduledCalls(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListScheduledCalls(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"scheduled": list})
	}
}

func handleCancelScheduledCall(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.CancelScheduledCall(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleFlushScheduled(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		n, err := svc.FlushDueScheduled(r.Context())
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"sent": n})
	}
}

func handleEventCreate(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Title       string     `json:"title"`
			Description string     `json:"description"`
			StartsAt    time.Time  `json:"starts_at"`
			EndsAt      *time.Time `json:"ends_at"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		e, err := svc.CreateEvent(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Title, req.Description, req.StartsAt, req.EndsAt)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, e)
	}
}

func handleEvents(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListEvents(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"events": list})
	}
}

func handleEventRSVP(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Response string `json:"response"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := svc.RSVPEvent(r.Context(), UserID(r.Context()), chi.URLParam(r, "eventId"), req.Response); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleAnnounce(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Body string `json:"body"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		a, err := svc.Announce(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Body)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, a)
	}
}

func handleAnnouncements(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListAnnouncements(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"announcements": list})
	}
}

func handleVoiceRoomStart(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string `json:"conversation_id"`
			Title          string `json:"title"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		room, err := svc.StartVoiceRoom(r.Context(), UserID(r.Context()), req.ConversationID, req.Title)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, room)
	}
}

func handleVoiceRoomGet(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		room, err := svc.VoiceRoomForConversation(r.Context(), UserID(r.Context()), chi.URLParam(r, "conversationId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, room)
	}
}

func handleVoiceRoomJoin(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		room, err := svc.JoinVoiceRoom(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, room)
	}
}

func handleVoiceRoomLeave(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.LeaveVoiceRoom(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleVoiceRoomClose(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.CloseVoiceRoom(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleGroupCallStart(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string `json:"conversation_id"`
			Kind           string `json:"kind"`
			SDPOffer       string `json:"sdp_offer"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := svc.StartGroupCall(r.Context(), UserID(r.Context()), req.ConversationID, req.Kind, req.SDPOffer)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleCallLinkCreate(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string `json:"conversation_id"`
			Kind           string `json:"kind"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		link, err := svc.CreateCallLink(r.Context(), UserID(r.Context()), req.ConversationID, req.Kind)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, link)
	}
}

func handleCallLinkJoin(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		c, err := svc.JoinCallLink(r.Context(), UserID(r.Context()), chi.URLParam(r, "token"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, c)
	}
}

func handleChannelReact(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Emoji string `json:"emoji"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		counts, err := svc.ReactChannelPost(r.Context(), UserID(r.Context()), chi.URLParam(r, "postId"), req.Emoji)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"reactions": counts})
	}
}

func handleCompanionSync(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		after, _ := strconv.ParseInt(r.URL.Query().Get("after_seq"), 10, 64)
		out, err := svc.CompanionSync(r.Context(), UserID(r.Context()), DeviceID(r.Context()), after)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, out)
	}
}

func handleClearMedia(svc *service.HighImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		n, err := svc.ClearMedia(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"hidden": n})
	}
}

func handleTranslate() http.HandlerFunc {
	// On-device translate: server returns pass-through; client uses local dictionary / package.
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Text           string `json:"text"`
			TargetLanguage string `json:"target_language"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Text == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"source_text":     req.Text,
			"target_language": req.TargetLanguage,
			"translated_text": req.Text, // client replaces via on-device engine
			"provider":        "on_device",
		})
	}
}
