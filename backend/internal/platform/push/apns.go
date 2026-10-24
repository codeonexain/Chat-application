package push

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

// APNSSender talks to Apple Push Notification service over HTTP/2.
type APNSSender struct {
	KeyID    string
	TeamID   string
	BundleID string
	Key      *ecdsa.PrivateKey
	Sandbox  bool
	HTTP     *http.Client
	Logger   *slog.Logger
	Fallback Sender

	mu    sync.Mutex
	jwt   string
	jwtAt time.Time
}

func NewAPNSFromEnv(logger *slog.Logger) Sender {
	keyID := strings.TrimSpace(os.Getenv("APNS_KEY_ID"))
	teamID := strings.TrimSpace(os.Getenv("APNS_TEAM_ID"))
	bundle := strings.TrimSpace(os.Getenv("APNS_BUNDLE_ID"))
	keyPath := strings.TrimSpace(os.Getenv("APNS_KEY_P8"))
	fallback := LogSender{Logger: logger}
	if keyID == "" || teamID == "" || bundle == "" || keyPath == "" {
		return fallback
	}
	raw, err := os.ReadFile(keyPath)
	if err != nil {
		if logger != nil {
			logger.Warn("apns key unreadable; using log sender", "err", err)
		}
		return fallback
	}
	block, _ := pem.Decode(raw)
	if block == nil {
		if logger != nil {
			logger.Warn("apns key pem decode failed; using log sender")
		}
		return fallback
	}
	parsed, err := x509.ParsePKCS8PrivateKey(block.Bytes)
	if err != nil {
		if logger != nil {
			logger.Warn("apns key parse failed; using log sender", "err", err)
		}
		return fallback
	}
	ecKey, ok := parsed.(*ecdsa.PrivateKey)
	if !ok {
		if logger != nil {
			logger.Warn("apns key is not ecdsa; using log sender")
		}
		return fallback
	}
	if logger != nil {
		logger.Info("apns sender ready", "bundle", bundle, "sandbox", envTruthy("APNS_SANDBOX"))
	}
	return &APNSSender{
		KeyID:    keyID,
		TeamID:   teamID,
		BundleID: bundle,
		Key:      ecKey,
		Sandbox:  envTruthy("APNS_SANDBOX"),
		HTTP:     &http.Client{Timeout: 10 * time.Second},
		Logger:   logger,
		Fallback: fallback,
	}
}

func (s *APNSSender) bearer() (string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.jwt != "" && time.Since(s.jwtAt) < 50*time.Minute {
		return s.jwt, nil
	}
	tok := jwt.NewWithClaims(jwt.SigningMethodES256, jwt.MapClaims{
		"iss": s.TeamID,
		"iat": time.Now().Unix(),
	})
	tok.Header["kid"] = s.KeyID
	signed, err := tok.SignedString(s.Key)
	if err != nil {
		return "", err
	}
	s.jwt = signed
	s.jwtAt = time.Now()
	return signed, nil
}

func (s *APNSSender) Send(ctx context.Context, token Token, job Job) error {
	if s == nil {
		return LogSender{}.Send(ctx, token, job)
	}
	if s.Key == nil {
		if s.Fallback != nil {
			return s.Fallback.Send(ctx, token, job)
		}
		return LogSender{Logger: s.Logger}.Send(ctx, token, job)
	}
	bearer, err := s.bearer()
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
	aps := map[string]any{
		"aps": map[string]any{
			"alert": map[string]string{"title": title, "body": body},
			"sound": "default",
		},
		"conversation_id": job.ConversationID,
		"message_id":      job.MessageID,
	}
	raw, _ := json.Marshal(aps)
	host := "https://api.push.apple.com"
	if s.Sandbox {
		host = "https://api.sandbox.push.apple.com"
	}
	url := fmt.Sprintf("%s/3/device/%s", host, token.Token)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(raw))
	if err != nil {
		return err
	}
	req.Header.Set("authorization", "bearer "+bearer)
	req.Header.Set("apns-topic", s.BundleID)
	req.Header.Set("apns-push-type", "alert")
	req.Header.Set("apns-priority", "10")
	if job.CollapseKey != "" {
		req.Header.Set("apns-collapse-id", job.CollapseKey)
	}
	client := s.HTTP
	if client == nil {
		client = &http.Client{Timeout: 10 * time.Second}
	}
	res, err := client.Do(req)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	respBody, _ := io.ReadAll(io.LimitReader(res.Body, 4096))
	if res.StatusCode >= 200 && res.StatusCode < 300 {
		return nil
	}
	text := strings.ToLower(string(respBody))
	if res.StatusCode == http.StatusGone ||
		strings.Contains(text, "unregistered") ||
		strings.Contains(text, "baddevicetoken") {
		return fmt.Errorf("%w: %s", ErrInvalidToken, strings.TrimSpace(string(respBody)))
	}
	return fmt.Errorf("apns status %d: %s", res.StatusCode, strings.TrimSpace(string(respBody)))
}
