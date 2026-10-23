package httpapi

import (
	"encoding/json"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/service"
)

type Dependencies struct {
	Auth   *service.AuthService
	Chat   *service.ChatService
	Hub    *realtime.Hub
	Presence *realtime.PresenceStore
	WSOrigin string
}

func NewRouter(deps Dependencies) http.Handler {
	r := chi.NewRouter()
	r.Use(middleware.RequestID)
	r.Use(middleware.RealIP)
	r.Use(middleware.Logger)
	r.Use(middleware.Recoverer)

	r.Get("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	r.Route("/v1", func(r chi.Router) {
		r.Post("/auth/signup", handleSignUp(deps.Auth))
		r.Post("/auth/signin", handleSignIn(deps.Auth))
		r.Get("/conversations/{id}/messages", handleListMessages(deps.Chat))
		r.Post("/conversations/{id}/messages", handleSendMessage(deps.Chat))
	})

	r.Get("/ws", handleWebSocket(deps.Hub, deps.Presence, deps.WSOrigin))
	return r
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}
