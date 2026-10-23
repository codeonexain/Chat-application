package httpapi

import (
	"context"
	"net/http"
	"strings"

	"github.com/relay/chat/internal/platform/apperr"
	"github.com/relay/chat/internal/service"
)

type ctxKey int

const (
	ctxUserID ctxKey = iota + 1
	ctxDeviceID
)

func withAuth(ctx context.Context, userID, deviceID string) context.Context {
	ctx = context.WithValue(ctx, ctxUserID, userID)
	ctx = context.WithValue(ctx, ctxDeviceID, deviceID)
	return ctx
}

func UserID(ctx context.Context) string {
	v, _ := ctx.Value(ctxUserID).(string)
	return v
}

func DeviceID(ctx context.Context) string {
	v, _ := ctx.Value(ctxDeviceID).(string)
	return v
}

func RequireAuth(auth *service.AuthService) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			header := r.Header.Get("Authorization")
			if !strings.HasPrefix(header, "Bearer ") {
				writeError(w, r, mustLogger(r), apperr.Unauthorized("missing bearer token"))
				return
			}
			raw := strings.TrimSpace(strings.TrimPrefix(header, "Bearer "))
			claims, err := auth.ParseAccess(raw)
			if err != nil {
				writeError(w, r, mustLogger(r), apperr.Unauthorized("invalid access token"))
				return
			}
			if _, err := auth.RequireActiveUser(r.Context(), claims.UserID); err != nil {
				writeError(w, r, mustLogger(r), mapServiceErr(err))
				return
			}
			next.ServeHTTP(w, r.WithContext(withAuth(r.Context(), claims.UserID, claims.DeviceID)))
		})
	}
}
