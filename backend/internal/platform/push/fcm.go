package push

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"strings"
	"time"
)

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

// FCMSender sends via FCM HTTP v1 when a project ID + OAuth access token provider is configured.
// For local/dev without credentials it falls back to LogSender behavior when AccessToken is empty.
type FCMSender struct {
	ProjectID   string
	AccessToken func(ctx context.Context) (string, error)
	HTTP        *http.Client
	Logger      *slog.Logger
	Fallback    Sender
}

func NewFCMFromEnv(logger *slog.Logger) Sender {
	project := os.Getenv("FCM_PROJECT_ID")
	credsPath := os.Getenv("FCM_CREDENTIALS_JSON")
	fallback := LogSender{Logger: logger}
	if project == "" || credsPath == "" {
		return fallback
	}
	// Credentials path is reserved for a future google oauth helper; until wired, log.
	logger.Info("fcm configured but oauth helper not loaded; using log sender", "project", project, "creds", credsPath)
	return fallback
}

func (s FCMSender) Send(ctx context.Context, token Token, job Job) error {
	if s.AccessToken == nil || s.ProjectID == "" {
		if s.Fallback != nil {
			return s.Fallback.Send(ctx, token, job)
		}
		return nil
	}
	access, err := s.AccessToken(ctx)
	if err != nil {
		return err
	}
	payload := map[string]any{
		"message": map[string]any{
			"token": token.Token,
			"notification": map[string]string{
				"title": job.Title,
				"body":  job.Body,
			},
			"data": map[string]string{
				"conversation_id": job.ConversationID,
				"message_id":      job.MessageID,
			},
			"android": map[string]any{
				"collapse_key": job.CollapseKey,
			},
		},
	}
	body, _ := json.Marshal(payload)
	url := fmt.Sprintf("https://fcm.googleapis.com/v1/projects/%s/messages:send", s.ProjectID)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+access)
	req.Header.Set("Content-Type", "application/json")
	client := s.HTTP
	if client == nil {
		client = &http.Client{Timeout: 10 * time.Second}
	}
	res, err := client.Do(req)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	raw, _ := io.ReadAll(io.LimitReader(res.Body, 4096))
	if res.StatusCode >= 300 {
		return fmt.Errorf("fcm status %d: %s", res.StatusCode, strings.TrimSpace(string(raw)))
	}
	return nil
}

// APNSSender is a no-op placeholder until certs are provided.
type APNSSender struct {
	Logger *slog.Logger
}

func (s APNSSender) Send(ctx context.Context, token Token, job Job) error {
	return LogSender{Logger: s.Logger}.Send(ctx, token, job)
}
