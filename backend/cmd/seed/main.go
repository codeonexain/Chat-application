package main

import (
	"context"
	"log"
	"time"

	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/postgres"
)

// Phase 0 seed: verifies connectivity and writes a bootstrap marker row.
// Domain seeds (demo users) arrive in Phase 1+.
func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	pool, err := postgres.Connect(ctx, cfg.PostgresDSN)
	if err != nil {
		log.Fatalf("postgres: %v", err)
	}
	defer pool.Close()

	_, err = pool.Exec(ctx, `
		CREATE TABLE IF NOT EXISTS bootstrap_meta (
			key TEXT PRIMARY KEY,
			value TEXT NOT NULL,
			updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
		)
	`)
	if err != nil {
		log.Fatalf("bootstrap table: %v", err)
	}

	_, err = pool.Exec(ctx, `
		INSERT INTO bootstrap_meta(key, value) VALUES ('phase', '0')
		ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = NOW()
	`)
	if err != nil {
		log.Fatalf("seed: %v", err)
	}
	log.Println("seed complete (phase 0 marker)")
}
