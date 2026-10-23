package main

import (
	"context"
	"log"
	"os"
	"time"

	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/postgres"
)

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

	sqlBytes, err := os.ReadFile("migrations/001_init.sql")
	if err != nil {
		log.Fatalf("read migration: %v", err)
	}

	if _, err := pool.Exec(ctx, string(sqlBytes)); err != nil {
		log.Fatalf("apply migration: %v", err)
	}
	log.Println("migrations applied")
}
