package httpapi

import (
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/service"
)

func handleOTPRequest(auth *service.AuthService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Email   string `json:"email"`
			Purpose string `json:"purpose"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := auth.RequestEmailOTP(r.Context(), req.Email, req.Purpose); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleOTPSignup(auth *service.AuthService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req authBody
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		sess, err := auth.CompleteOTPSignup(r.Context(), req.Name, req.Email, req.Password, req.Code, service.DeviceInput{
			Platform: req.Platform, DeviceName: req.DeviceName, AppVersion: req.AppVersion,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, sess)
	}
}

func handleOTPSignIn(auth *service.AuthService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Email      string `json:"email"`
			Code       string `json:"code"`
			Platform   string `json:"platform"`
			DeviceName string `json:"device_name"`
			AppVersion string `json:"app_version"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		sess, err := auth.CompleteOTPSignIn(r.Context(), req.Email, req.Code, service.DeviceInput{
			Platform: req.Platform, DeviceName: req.DeviceName, AppVersion: req.AppVersion,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, sess)
	}
}

func handleOTPVerifyEmail(auth *service.AuthService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Email string `json:"email"`
			Code  string `json:"code"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := auth.VerifyEmailOTP(r.Context(), UserID(r.Context()), req.Email, req.Code); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleChannelCreate(svc *service.ChannelService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Name        string `json:"name"`
			Handle      string `json:"handle"`
			Description string `json:"description"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := svc.Create(r.Context(), UserID(r.Context()), req.Name, req.Handle, req.Description)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleChannelDiscover(svc *service.ChannelService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.Discover(r.Context(), UserID(r.Context()), r.URL.Query().Get("q"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"channels": list})
	}
}

func handleChannelFollowing(svc *service.ChannelService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.Following(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"channels": list})
	}
}

func handleChannelGet(svc *service.ChannelService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		c, err := svc.Get(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, c)
	}
}

func handleChannelFollow(svc *service.ChannelService, follow bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var err error
		if follow {
			err = svc.Follow(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		} else {
			err = svc.Unfollow(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		}
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleChannelPosts(svc *service.ChannelService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := svc.ListPosts(r.Context(), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"posts": list})
	}
}

func handleChannelPostCreate(svc *service.ChannelService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Body    string  `json:"body"`
			MediaID *string `json:"media_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		p, err := svc.Post(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Body, req.MediaID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, p)
	}
}
