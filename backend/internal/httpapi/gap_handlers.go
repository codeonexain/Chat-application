package httpapi

import (
	"encoding/json"
	"net/http"
	"strconv"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/service"
)

func handleCommunityCreate(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Name        string `json:"name"`
			Description string `json:"description"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := svc.Create(r.Context(), UserID(r.Context()), req.Name, req.Description)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleCommunityList(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.List(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"communities": list})
	}
}

func handleCommunityGet(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		c, err := svc.Get(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, c)
	}
}

func handleCommunityUpdate(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Name        string `json:"name"`
			Description string `json:"description"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := svc.Update(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Name, req.Description); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleCommunityAddMember(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			UserID string `json:"user_id"`
			Role   string `json:"role"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.UserID) == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := svc.AddMember(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.UserID, req.Role); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleCommunityRemoveMember(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.RemoveMember(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), chi.URLParam(r, "userId")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleCommunityLinkGroup(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string `json:"conversation_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.ConversationID == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := svc.LinkGroup(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.ConversationID); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleCommunityUnlinkGroup(svc *service.CommunityService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := svc.UnlinkGroup(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), chi.URLParam(r, "conversationId")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleStickerPacks(svc *service.StickerService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListPacks(r.Context())
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"packs": list})
	}
}

func handleStickerPack(svc *service.StickerService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, err := svc.GetPack(r.Context(), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handleGIFSearch(svc *service.StickerService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query().Get("q")
		limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
		list, err := svc.SearchGIFs(r.Context(), q, limit)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"gifs": list})
	}
}

func handleDeviceLinkCreate(auth *service.AuthService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		code, err := auth.CreateDeviceLinkCode(r.Context(), UserID(r.Context()), DeviceID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, code)
	}
}

func handleDeviceLinkRedeem(auth *service.AuthService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Code       string `json:"code"`
			Platform   string `json:"platform"`
			DeviceName string `json:"device_name"`
			AppVersion string `json:"app_version"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		sess, err := auth.RedeemDeviceLink(r.Context(), req.Code, service.DeviceInput{
			Platform: req.Platform, DeviceName: req.DeviceName, AppVersion: req.AppVersion,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, sess)
	}
}
