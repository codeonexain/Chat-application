package push

import (
	"context"
	"errors"
	"log/slog"
	"os"
	"strings"
)

// ErrInvalidToken means the provider rejected the device token; caller should delete it.
var ErrInvalidToken = errors.New("push: invalid token")

type Job struct {
	UserID         string `json:"user_id"`
	ConversationID string `json:"conversation_id"`
	MessageID      string `json:"message_id"`
	CollapseKey    string `json:"collapse_key"`
	Title          string `json:"title"`
	Body           string `json:"body"`
}

type Token struct {
	UserID   string
	DeviceID string
	Provider string
	Token    string
}

type Sender interface {
	Send(ctx context.Context, token Token, job Job) error
}

// LogSender is the default/dev sender.
type LogSender struct {
	Logger *slog.Logger
}

func (s LogSender) Send(_ context.Context, token Token, job Job) error {
	if s.Logger != nil {
		s.Logger.Info("push.dispatch",
			"provider", token.Provider,
			"user_id", token.UserID,
			"title", job.Title,
			"body", job.Body,
			"conversation_id", job.ConversationID,
		)
	}
	return nil
}

// Router dispatches by provider (fcm / apns / web).
type Router struct {
	FCM  Sender
	APNS Sender
	Web  Sender
	Log  Sender
}

func (r Router) Send(ctx context.Context, token Token, job Job) error {
	p := strings.ToLower(token.Provider)
	switch p {
	case "fcm":
		if r.FCM != nil {
			return r.FCM.Send(ctx, token, job)
		}
	case "apns":
		if r.APNS != nil {
			return r.APNS.Send(ctx, token, job)
		}
	case "web":
		if r.Web != nil {
			return r.Web.Send(ctx, token, job)
		}
	}
	if r.Log != nil {
		return r.Log.Send(ctx, token, job)
	}
	return LogSender{}.Send(ctx, token, job)
}

// NewFromEnv builds a multi-provider router. Missing credentials → LogSender.
func NewFromEnv(logger *slog.Logger) Sender {
	log := LogSender{Logger: logger}
	return Router{
		FCM:  NewFCMFromEnv(logger),
		APNS: NewAPNSFromEnv(logger),
		Web:  log,
		Log:  log,
	}
}

func envTruthy(k string) bool {
	v := strings.ToLower(strings.TrimSpace(os.Getenv(k)))
	return v == "1" || v == "true" || v == "yes"
}
