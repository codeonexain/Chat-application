package httpapi

import (
	"net/http"

	"github.com/relay/chat/internal/platform/health"
	"github.com/relay/chat/internal/realtime"
)

func handleLive(reg *health.Registry) http.HandlerFunc {
	return func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, reg.Live())
	}
}

func handleReady(reg *health.Registry) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		status, ok := reg.Ready(r.Context())
		code := http.StatusOK
		if !ok {
			code = http.StatusServiceUnavailable
		}
		writeJSON(w, code, status)
	}
}

func handleMeta(version, env string, hub *realtime.Hub) http.HandlerFunc {
	return func(w http.ResponseWriter, _ *http.Request) {
		out := map[string]any{
			"service": "relay-api",
			"version": version,
			"env":     env,
			"phase":   "2",
		}
		if hub != nil {
			out["ws_connections"] = hub.ConnCount()
		}
		writeJSON(w, http.StatusOK, out)
	}
}
