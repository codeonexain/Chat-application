package httpapi

import (
	"log/slog"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/health"
	"github.com/relay/chat/internal/platform/ratelimit"
	"github.com/relay/chat/internal/platform/wsticket"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/service"
)

const APIVersion = "0.3.0"

type Dependencies struct {
	Config      config.Config
	Logger      *slog.Logger
	Health      *health.Registry
	Limiter     *ratelimit.Limiter
	OpenAPIPath string
	Auth        *service.AuthService
	Account     *service.AccountService
	Chat        *service.ChatService
	Hub         *realtime.Hub
	Presence    *realtime.PresenceStore
	Tickets     *wsticket.Store
}

func NewRouter(deps Dependencies) http.Handler {
	r := chi.NewRouter()
	for _, mw := range MiddlewareStack(deps.Config, deps.Logger, deps.Limiter) {
		r.Use(mw)
	}
	r.Use(InjectLogger(deps.Logger))

	r.Get("/", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/docs", http.StatusFound)
	})
	r.Get("/healthz", handleLive(deps.Health))
	r.Get("/readyz", handleReady(deps.Health))
	r.Get("/v1/meta", handleMeta(APIVersion, deps.Config.AppEnv))
	r.Get("/openapi.yaml", handleOpenAPI(deps.OpenAPIPath))
	r.Get("/docs", handleSwaggerUI())
	r.Get("/docs/", handleSwaggerUI())
	r.Get("/swagger", handleSwaggerUI())

	if deps.Tickets != nil && deps.Hub != nil && deps.Chat != nil {
		r.Get("/v1/ws", handleWebSocket(deps.Tickets, deps.Hub, deps.Presence, deps.Chat, deps.Config.WSAllowOrigin, deps.Logger))
	}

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

				if deps.Chat != nil {
					r.Post("/contacts/discover", handleDiscover(deps.Chat))
					r.Get("/conversations", handleListConversations(deps.Chat))
					r.Post("/conversations/direct", handleCreateDirect(deps.Chat))
					r.Get("/conversations/{id}/messages", handleListMessages(deps.Chat))
					r.Post("/conversations/{id}/messages", handleSendMessage(deps.Chat))
					r.Post("/conversations/{id}/read", handleRead(deps.Chat))
					r.Patch("/messages/{messageId}", handleEditMessage(deps.Chat))
					r.Delete("/messages/{messageId}", handleDeleteMessage(deps.Chat))
					r.Post("/messages/{messageId}/delivered", handleDelivered(deps.Chat))
					r.Post("/messages/{messageId}/reactions", handleReact(deps.Chat))
					r.Post("/sync", handleSync(deps.Chat))
					if deps.Tickets != nil {
						r.Post("/ws/ticket", handleIssueWSTicket(deps.Tickets))
					}
				}
			})
		})
	}

	return r
}
