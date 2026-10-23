package config

import (
	"os"
	"testing"
)

func TestValidateRequiresDSNAndJWT(t *testing.T) {
	t.Setenv("POSTGRES_DSN", "")
	t.Setenv("JWT_SECRET", "")
	_, err := Load()
	if err == nil {
		t.Fatal("expected error for missing env")
	}
}

func TestLoadOK(t *testing.T) {
	t.Setenv("POSTGRES_DSN", "postgres://relay:relay@localhost:5432/relay?sslmode=disable")
	t.Setenv("JWT_SECRET", "dev-secret-change-me-please-use-long-value")
	t.Setenv("APP_ENV", "development")
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.HTTPAddr == "" {
		t.Fatal("HTTPAddr empty")
	}
}

func TestProductionRejectsWeakJWT(t *testing.T) {
	t.Setenv("POSTGRES_DSN", "postgres://x")
	t.Setenv("JWT_SECRET", "dev-secret-change-me")
	t.Setenv("APP_ENV", "production")
	_, err := Load()
	if err == nil {
		t.Fatal("expected weak jwt rejection")
	}
}

func TestMalformedAppEnv(t *testing.T) {
	t.Setenv("POSTGRES_DSN", "postgres://x")
	t.Setenv("JWT_SECRET", "abcdefghijklmnopqrstuvwxyz012345")
	t.Setenv("APP_ENV", "nope")
	_, err := Load()
	if err == nil {
		t.Fatal("expected app env error")
	}
	_ = os.Unsetenv("APP_ENV")
}
