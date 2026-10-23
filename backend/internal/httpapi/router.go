package httpapi

import (
	"log/slog"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/health"
	"github.com/relay/chat/internal/platform/ratelimit"
	"github.com/relay/chat/internal/service"
)

const APIVersion = "0.2.0"

type Dependencies struct {
	Config      config.Config
	Logger      *slog.Logger
	Health      *health.Registry
	Limiter     *ratelimit.Limiter
	OpenAPIPath string
	Auth        *service.AuthService
	Account     *service.AccountService
}

func NewRouter(deps Dependencies) http.Handler {
	r := chi.NewRouter()
	for _, mw := range MiddlewareStack(deps.Config, deps.Logger, deps.Limiter) {
		r.Use(mw)
	}
	r.Use(InjectLogger(deps.Logger))

	r.Get("/healthz", handleLive(deps.Health))
	r.Get("/readyz", handleReady(deps.Health))
	r.Get("/v1/meta", handleMeta(APIVersion, deps.Config.AppEnv))
	r.Get("/openapi.yaml", handleOpenAPI(deps.OpenAPIPath))
	r.Get("/docs", handleSwaggerUI())
	r.Get("/swagger", handleSwaggerUI())

	if deps.Auth != nil && deps.Account != nil {
		r.Route("/v1", func(r chi.Router) {
			r.Post("/auth/signup", handleSignUp(deps.Auth))
			r.Post("/auth/signin", handleSignIn(deps.Auth))
			r.Post("/auth/token/refresh", handleRefresh(deps.Auth))

			r.Group(func(r chi.Router) {
				r.Use(RequireAuth(deps.Auth))
				r.Post("/auth/logout", handleLogout(deps.Auth))
				r.Post("/auth/logout-all", handleLogoutAll(deps.Auth))
				r.Delete("/account", handleDeleteAccount(deps.Auth))

				r.Get("/me/profile", handleGetProfile(deps.Account))
				r.Patch("/me/profile", handlePatchProfile(deps.Account))
				r.Get("/me/privacy", handleGetPrivacy(deps.Account))
				r.Patch("/me/privacy", handlePatchPrivacy(deps.Account))

				r.Get("/devices", handleListDevices(deps.Account))
				r.Delete("/devices/{id}", handleRevokeDevice(deps.Account))

				r.Get("/blocks", handleListBlocks(deps.Account))
				r.Post("/blocks", handleBlock(deps.Account))
				r.Delete("/blocks/{userId}", handleUnblock(deps.Account))
			})
		})
	}

	return r
}
