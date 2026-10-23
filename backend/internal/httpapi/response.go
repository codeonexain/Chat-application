package httpapi

import (
	"encoding/json"
	"log/slog"
	"net/http"

	"github.com/relay/chat/internal/platform/apperr"
	"github.com/relay/chat/internal/platform/logx"
)

type errorBody struct {
	Error errorPayload `json:"error"`
}

type errorPayload struct {
	Code      apperr.Code     `json:"code"`
	Message   string          `json:"message"`
	RequestID string          `json:"request_id,omitempty"`
	Details   map[string]any  `json:"details,omitempty"`
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, r *http.Request, logger *slog.Logger, err error) {
	requestID := logx.RequestID(r.Context())
	ae, ok := apperr.As(err)
	if !ok {
		ae = apperr.Internal(err)
	}

	log := logx.FromContext(r.Context(), logger)
	if ae.HTTPStatus >= 500 {
		log.Error("request failed", "code", ae.Code, "err", ae.Err, "message", ae.Message)
	} else {
		log.Warn("request rejected", "code", ae.Code, "message", ae.Message)
	}

	// Never expose internal err / stack to clients.
	writeJSON(w, ae.HTTPStatus, errorBody{Error: errorPayload{
		Code:      ae.Code,
		Message:   ae.Message,
		RequestID: requestID,
		Details:   ae.Details,
	}})
}
