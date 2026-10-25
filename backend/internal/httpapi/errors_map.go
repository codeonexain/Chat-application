package httpapi

import (
	"context"
	"errors"
	"log/slog"
	"net/http"

	"github.com/relay/chat/internal/platform/apperr"
	"github.com/relay/chat/internal/platform/logx"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

type requestLoggerKey struct{}

func withLogger(ctx context.Context, logger *slog.Logger) context.Context {
	return context.WithValue(ctx, requestLoggerKey{}, logger)
}

func mustLogger(r *http.Request) *slog.Logger {
	if v, ok := r.Context().Value(requestLoggerKey{}).(*slog.Logger); ok && v != nil {
		return v
	}
	return slog.Default()
}

func InjectLogger(logger *slog.Logger) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			next.ServeHTTP(w, r.WithContext(withLogger(r.Context(), logx.FromContext(r.Context(), logger))))
		})
	}
}

func mapServiceErr(err error) *apperr.Error {
	switch {
	case errors.Is(err, service.ErrValidation):
		return apperr.BadRequest("validation failed")
	case errors.Is(err, service.ErrInvalidCredentials):
		return apperr.Unauthorized("invalid email or password")
	case errors.Is(err, service.ErrEmailTaken):
		return apperr.Conflict("email already registered")
	case errors.Is(err, service.ErrUnauthorized):
		return apperr.Unauthorized("unauthorized")
	case errors.Is(err, service.ErrForbidden):
		return apperr.New(apperr.CodeForbidden, http.StatusForbidden, "forbidden")
	case errors.Is(err, service.ErrNotFound), errors.Is(err, repository.ErrNotFound):
		return apperr.NotFound("not found")
	case errors.Is(err, service.ErrAccountDisabled):
		return apperr.New(apperr.CodeForbidden, http.StatusForbidden, "account disabled")
	case errors.Is(err, service.ErrUnavailable):
		return apperr.New(apperr.CodeUnavailable, http.StatusServiceUnavailable, "service unavailable")
	case errors.Is(err, service.ErrOTPInvalid):
		return apperr.Unauthorized("invalid or expired code")
	default:
		return apperr.Internal(err)
	}
}
