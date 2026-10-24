package httpapi

import (
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/service"
)

type profilePatch struct {
	DisplayName string  `json:"display_name"`
	About       string  `json:"about"`
	AvatarURL   *string `json:"avatar_url"`
}

type privacyPatch struct {
	LastSeenVisibility     string `json:"last_seen_visibility"`
	ReadReceiptsEnabled    *bool  `json:"read_receipts_enabled"`
	ProfilePhotoVisibility string `json:"profile_photo_visibility"`
	AddPermission          string `json:"add_permission"`
	QuietHoursEnabled      *bool  `json:"quiet_hours_enabled"`
	QuietHoursStart        *int   `json:"quiet_hours_start"`
	QuietHoursEnd          *int   `json:"quiet_hours_end"`
}

type blockBody struct {
	UserID string `json:"user_id"`
}

func handleGetProfile(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, err := acct.GetProfile(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handlePatchProfile(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req profilePatch
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		p, err := acct.UpdateProfile(r.Context(), UserID(r.Context()), req.DisplayName, req.About, req.AvatarURL)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handleGetPrivacy(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, err := acct.GetPrivacy(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handlePatchPrivacy(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		cur, err := acct.GetPrivacy(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		var req privacyPatch
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if req.LastSeenVisibility != "" {
			cur.LastSeenVisibility = req.LastSeenVisibility
		}
		if req.ProfilePhotoVisibility != "" {
			cur.ProfilePhotoVisibility = req.ProfilePhotoVisibility
		}
		if req.AddPermission != "" {
			cur.AddPermission = req.AddPermission
		}
		if req.ReadReceiptsEnabled != nil {
			cur.ReadReceiptsEnabled = *req.ReadReceiptsEnabled
		}
		if req.QuietHoursEnabled != nil {
			cur.QuietHoursEnabled = *req.QuietHoursEnabled
		}
		if req.QuietHoursStart != nil {
			cur.QuietHoursStart = *req.QuietHoursStart
		}
		if req.QuietHoursEnd != nil {
			cur.QuietHoursEnd = *req.QuietHoursEnd
		}
		p, err := acct.UpdatePrivacy(r.Context(), cur)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handleListDevices(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := acct.ListDevices(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"devices": list})
	}
}

func handleRevokeDevice(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id := chi.URLParam(r, "id")
		if err := acct.RevokeDevice(r.Context(), UserID(r.Context()), id); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "revoked"})
	}
}

func handleListBlocks(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := acct.ListBlocks(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string][]domain.Block{"blocks": list})
	}
}

func handleBlock(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req blockBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.UserID == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := acct.Block(r.Context(), UserID(r.Context()), req.UserID); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, map[string]string{"status": "blocked"})
	}
}

func handleUnblock(acct *service.AccountService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id := chi.URLParam(r, "userId")
		if err := acct.Unblock(r.Context(), UserID(r.Context()), id); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "unblocked"})
	}
}
