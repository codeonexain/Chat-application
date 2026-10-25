package httpapi

import (
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/service"
)

func handlePrivacyGet(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, err := svc.GetPrivacy(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handlePrivacySet(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req domain.ConversationPrivacy
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		p, err := svc.SetPrivacy(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handleThemePresets(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ThemePresets(r.Context())
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"presets": list})
	}
}

func handleThemeApply(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Key string `json:"key"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		t, err := svc.ApplyTheme(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Key)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, t)
	}
}

func handleTransferCreate(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		pack, err := svc.CreateTransfer(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, pack)
	}
}

func handleTransferRedeem(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Code         string `json:"code"`
			DeviceLabel  string `json:"device_label"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if req.DeviceLabel == "" {
			req.DeviceLabel = "imported-device"
		}
		pack, err := svc.RedeemTransfer(r.Context(), req.Code, req.DeviceLabel)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, pack)
	}
}

func handleHighlights(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListHighlights(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"highlights": list})
	}
}

func handleHighlightAdd(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			MessageID string `json:"message_id"`
			Note      string `json:"note"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		h, err := svc.AddHighlight(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.MessageID, req.Note)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, h)
	}
}

func handleHighlightRemove(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.RemoveHighlight(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), chi.URLParam(r, "highlightId")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleGroupOnline(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		out, err := svc.GroupOnline(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, out)
	}
}

func handleViewOnceOpen(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		out, err := svc.OpenViewOnce(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, out)
	}
}

func handleStickerMakerCreate(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Kind          string  `json:"kind"`
			Emoji         string  `json:"emoji"`
			ImageURL      string  `json:"image_url"`
			SourceMediaID *string `json:"source_media_id"`
			Frames        int     `json:"frames"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		item, err := svc.MakeSticker(r.Context(), UserID(r.Context()), req.Kind, req.Emoji, req.ImageURL, req.SourceMediaID, req.Frames)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, item)
	}
}

func handleStickerMakerList(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListMakerStickers(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"items": list})
	}
}

func handlePollVoters(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		out, err := svc.PollVoters(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, out)
	}
}

func handlePollCreateGroup(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			OptionID string `json:"option_id"`
			Title    string `json:"title"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := svc.CreateGroupFromPollOption(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), req.OptionID, req.Title)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleRichMissedNote(svc *service.PolishService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Kind        string  `json:"kind"`
			Body        string  `json:"body"`
			MediaID     *string `json:"media_id"`
			DurationMs  int     `json:"duration_ms"`
			Transcript  string  `json:"transcript"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		n, err := svc.LeaveRichMissedNote(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Kind, req.Body, req.MediaID, req.DurationMs, req.Transcript)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, n)
	}
}
