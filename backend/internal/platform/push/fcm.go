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

	"golang.org/x/oauth2"
	"golang.org/x/oauth2/google"
)

const fcmScope = "https://www.googleapis.com/auth/firebase.messaging"

// FCMSender sends via FCM HTTP v1.
type FCMSender struct {
	ProjectID string
	TokenSrc  oauth2.TokenSource
	HTTP      *http.Client
	Logger    *slog.Logger
	Fallback  Sender
}

func NewFCMFromEnv(logger *slog.Logger) Sender {
	project := strings.TrimSpace(os.Getenv("FCM_PROJECT_ID"))
	credsPath := strings.TrimSpace(os.Getenv("FCM_CREDENTIALS_JSON"))
	fallback := LogSender{Logger: logger}
	if project == "" || credsPath == "" {
		return fallback
	}
	raw, err := os.ReadFile(credsPath)
	if err != nil {
		if logger != nil {
			logger.Warn("fcm credentials unreadable; using log sender", "err", err)
		}
		return fallback
	}
	cfg, err := google.JWTConfigFromJSON(raw, fcmScope)
	if err != nil {
		if logger != nil {
			logger.Warn("fcm jwt config failed; using log sender", "err", err)
		}
		return fallback
	}
	if logger != nil {
		logger.Info("fcm sender ready", "project", project)
	}
	return FCMSender{
		ProjectID: project,
		TokenSrc:  cfg.TokenSource(context.Background()),
		HTTP:      &http.Client{Timeout: 10 * time.Second},
		Logger:    logger,
		Fallback:  fallback,
	}
}

func (s FCMSender) Send(ctx context.Context, token Token, job Job) error {
	if s.TokenSrc == nil || s.ProjectID == "" {
		if s.Fallback != nil {
			return s.Fallback.Send(ctx, token, job)
		}
		return nil
	}
	access, err := s.TokenSrc.Token()
	if err != nil {
		return err
	}
	title := job.Title
	if title == "" {
		title = "Relay"
	}
	body := job.Body
	if body == "" {
		body = "New message"
	}
	collapse := job.CollapseKey
	if collapse == "" {
		collapse = job.ConversationID
	}
	payload := map[string]any{
		"message": map[string]any{
			"token": token.Token,
			"notification": map[string]string{
				"title": title,
				"body":  body,
			},
			"data": map[string]string{
				"conversation_id": job.ConversationID,
				"message_id":      job.MessageID,
			},
			"android": map[string]any{
				"collapse_key": collapse,
				"priority":     "high",
			},
		},
	}
	raw, _ := json.Marshal(payload)
	url := fmt.Sprintf("https://fcm.googleapis.com/v1/projects/%s/messages:send", s.ProjectID)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(raw))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+access.AccessToken)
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
	respBody, _ := io.ReadAll(io.LimitReader(res.Body, 8192))
	if res.StatusCode >= 200 && res.StatusCode < 300 {
		return nil
	}
	text := strings.ToLower(string(respBody))
	if res.StatusCode == http.StatusNotFound ||
		strings.Contains(text, "unregistered") ||
		strings.Contains(text, "invalidargument") ||
		strings.Contains(text, "registration-token-not-registered") {
		return fmt.Errorf("%w: %s", ErrInvalidToken, strings.TrimSpace(string(respBody)))
	}
	return fmt.Errorf("fcm status %d: %s", res.StatusCode, strings.TrimSpace(string(respBody)))
}
