package httpapi_test

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/httpapi"
	"github.com/relay/chat/internal/platform/health"
	"github.com/relay/chat/internal/platform/ratelimit"
)

func newTestRouter(t *testing.T) http.Handler {
	t.Helper()
	dir := t.TempDir()
	spec := filepath.Join(dir, "openapi.yaml")
	if err := os.WriteFile(spec, []byte("openapi: 3.0.3\ninfo:\n  title: t\n  version: 0\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	cfg := config.Config{
		AppEnv:                "test",
		CORSAllowOrigins:      []string{"http://localhost:3000"},
		RequestBodyLimitBytes: 1 << 20,
		RateLimitRPS:          1000,
		RateLimitBurst:        1000,
	}
	reg := health.NewRegistry(time.Second)
	return httpapi.NewRouter(httpapi.Dependencies{
		Config:      cfg,
		Logger:      slog.New(slog.NewTextHandler(io.Discard, nil)),
		Health:      reg,
		Limiter:     ratelimit.New(cfg.RateLimitRPS, cfg.RateLimitBurst),
		OpenAPIPath: spec,
	})
}

func TestHealthz(t *testing.T) {
	rr := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	newTestRouter(t).ServeHTTP(rr, req)
	if rr.Code != http.StatusOK {
		t.Fatalf("status %d", rr.Code)
	}
	if rr.Header().Get("X-Request-ID") == "" {
		t.Fatal("missing request id")
	}
	if rr.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Fatal("missing security header")
	}
}

func TestReadyzOKWhenNoFailingChecks(t *testing.T) {
	rr := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/readyz", nil)
	newTestRouter(t).ServeHTTP(rr, req)
	if rr.Code != http.StatusOK {
		t.Fatalf("status %d body %s", rr.Code, rr.Body.String())
	}
}

func TestReadyzDraining(t *testing.T) {
	dir := t.TempDir()
	spec := filepath.Join(dir, "openapi.yaml")
	_ = os.WriteFile(spec, []byte("openapi: 3.0.3\ninfo:\n  title: t\n  version: 0\n"), 0o644)
	cfg := config.Config{AppEnv: "test", RequestBodyLimitBytes: 1 << 20, RateLimitRPS: 100, RateLimitBurst: 100, CORSAllowOrigins: []string{}}
	reg := health.NewRegistry(time.Second)
	reg.SetDraining(true)
	h := httpapi.NewRouter(httpapi.Dependencies{
		Config: cfg, Logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
		Health: reg, Limiter: ratelimit.New(100, 100), OpenAPIPath: spec,
	})
	rr := httptest.NewRecorder()
	h.ServeHTTP(rr, httptest.NewRequest(http.MethodGet, "/readyz", nil))
	if rr.Code != http.StatusServiceUnavailable {
		t.Fatalf("status %d", rr.Code)
	}
}

func TestMetaAndOpenAPI(t *testing.T) {
	h := newTestRouter(t)
	rr := httptest.NewRecorder()
	h.ServeHTTP(rr, httptest.NewRequest(http.MethodGet, "/v1/meta", nil))
	if rr.Code != 200 {
		t.Fatal(rr.Body.String())
	}
	var meta map[string]any
	_ = json.Unmarshal(rr.Body.Bytes(), &meta)
	if meta["phase"] != "2" {
		t.Fatalf("phase %q", meta["phase"])
	}
	if meta["version"] != httpapi.APIVersion {
		t.Fatalf("version %v want %s", meta["version"], httpapi.APIVersion)
	}

	rr2 := httptest.NewRecorder()
	h.ServeHTTP(rr2, httptest.NewRequest(http.MethodGet, "/openapi.yaml", nil))
	if rr2.Code != 200 {
		t.Fatal(rr2.Body.String())
	}
}

func TestCORSAllowList(t *testing.T) {
	h := newTestRouter(t)
	rr := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	req.Header.Set("Origin", "http://localhost:3000")
	h.ServeHTTP(rr, req)
	if rr.Header().Get("Access-Control-Allow-Origin") != "http://localhost:3000" {
		t.Fatal("cors allow missing")
	}

	rr2 := httptest.NewRecorder()
	req2 := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	req2.Header.Set("Origin", "http://evil.example")
	h.ServeHTTP(rr2, req2)
	if rr2.Header().Get("Access-Control-Allow-Origin") != "" {
		t.Fatal("evil origin should not be allowed")
	}
}

func TestRateLimit(t *testing.T) {
	dir := t.TempDir()
	spec := filepath.Join(dir, "openapi.yaml")
	_ = os.WriteFile(spec, []byte("openapi: 3.0.3\ninfo:\n  title: t\n  version: 0\n"), 0o644)
	cfg := config.Config{AppEnv: "test", RequestBodyLimitBytes: 1 << 20, RateLimitRPS: 1, RateLimitBurst: 1, CORSAllowOrigins: []string{}}
	h := httpapi.NewRouter(httpapi.Dependencies{
		Config: cfg, Logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
		Health: health.NewRegistry(time.Second), Limiter: ratelimit.New(1, 1), OpenAPIPath: spec,
	})
	rr1 := httptest.NewRecorder()
	h.ServeHTTP(rr1, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	rr2 := httptest.NewRecorder()
	h.ServeHTTP(rr2, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if rr2.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429 got %d", rr2.Code)
	}
	var body map[string]any
	_ = json.Unmarshal(rr2.Body.Bytes(), &body)
	errObj := body["error"].(map[string]any)
	if errObj["code"] != "RATE_LIMITED" {
		t.Fatalf("code %v", errObj["code"])
	}
}
