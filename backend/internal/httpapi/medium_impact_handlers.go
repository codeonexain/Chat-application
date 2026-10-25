package httpapi

import (
	"encoding/json"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/service"
)

func handleMessageInfo(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		info, err := svc.MessageInfo(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, info)
	}
}

func handleEditHistory(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.EditHistory(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"edits": list})
	}
}

func handleEditWithHistory(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Body string `json:"body"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := svc.EditWithHistory(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), req.Body)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, msg)
	}
}

func handleThemeGet(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		t, err := svc.GetTheme(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, t)
	}
}

func handleThemeSet(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			WallpaperKey string `json:"wallpaper_key"`
			WallpaperURL string `json:"wallpaper_url"`
			BubbleTint   string `json:"bubble_tint"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		t, err := svc.SetTheme(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.WallpaperKey, req.WallpaperURL, req.BubbleTint)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, t)
	}
}

func handleBroadcastCreate(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Name      string   `json:"name"`
			MemberIDs []string `json:"member_ids"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		list, err := svc.CreateBroadcast(r.Context(), UserID(r.Context()), req.Name, req.MemberIDs)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, list)
	}
}

func handleBroadcasts(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListBroadcasts(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"lists": list})
	}
}

func handleBroadcastDelete(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.DeleteBroadcast(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleBroadcastSend(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Body string `json:"body"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		n, err := svc.SendBroadcast(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Body)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"sent": n})
	}
}

func handleSendLocation(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Lat             float64 `json:"lat"`
			Lng             float64 `json:"lng"`
			Label           string  `json:"label"`
			LiveMinutes     int     `json:"live_minutes"`
			ClientMessageID string  `json:"client_message_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := svc.SendLocation(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Lat, req.Lng, req.Label, req.LiveMinutes, req.ClientMessageID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}

func handleSendContact(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Contact         domain.ContactPayload `json:"contact"`
			ClientMessageID string                `json:"client_message_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := svc.SendContact(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Contact, req.ClientMessageID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}

func handleSendAlbum(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			MediaIDs        []string `json:"media_ids"`
			Caption         string   `json:"caption"`
			ClientMessageID string   `json:"client_message_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := svc.SendAlbum(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.MediaIDs, req.Caption, req.ClientMessageID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}

func handleConvEventCreate(svc *service.MediumImpactService) http.HandlerFunc {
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
		e, err := svc.CreateConvEvent(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Title, req.Description, req.StartsAt, req.EndsAt)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, e)
	}
}

func handleConvEvents(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListConvEvents(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"events": list})
	}
}

func handleConvEventRSVP(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Response string `json:"response"`
			PlusOnes int    `json:"plus_ones"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := svc.RSVPConvEvent(r.Context(), UserID(r.Context()), chi.URLParam(r, "eventId"), req.Response, req.PlusOnes); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleMissedCallNote(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Kind    string  `json:"kind"`
			Body    string  `json:"body"`
			MediaID *string `json:"media_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		n, err := svc.LeaveMissedCallNote(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Kind, req.Body, req.MediaID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, n)
	}
}

func handleMissedCallNotes(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListMissedCallNotes(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"notes": list})
	}
}

func handleCallLinkJoinNotify(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		c, err := svc.NotifyCallLinkJoin(r.Context(), UserID(r.Context()), chi.URLParam(r, "token"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, c)
	}
}

func handleUserStickers(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListUserStickers(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"stickers": list})
	}
}

func handleUserStickerCreate(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Emoji    string  `json:"emoji"`
			ImageURL string  `json:"image_url"`
			MediaID  *string `json:"media_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		st, err := svc.CreateUserSticker(r.Context(), UserID(r.Context()), req.Emoji, req.ImageURL, req.MediaID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, st)
	}
}

func handleStickerSuggest(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.SuggestStickers(r.Context(), r.URL.Query().Get("emoji"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"stickers": list})
	}
}

func handleConversationStorage(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		st, err := svc.Storage(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, st)
	}
}

func handleChatExport(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		exp, err := svc.ExportChat(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, exp)
	}
}

func handleChatExportGet(svc *service.MediumImpactService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		exp, err := svc.GetExport(r.Context(), UserID(r.Context()), chi.URLParam(r, "exportId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, exp)
	}
}
