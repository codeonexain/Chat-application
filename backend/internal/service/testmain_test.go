package service_test

import (
	"context"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/joho/godotenv"
	"github.com/relay/chat/internal/platform/migrate"
	"github.com/relay/chat/internal/platform/postgres"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

type testStack struct {
	ctx     context.Context
	pool    *pgxpool.Pool
	auth    *service.AuthService
	account *service.AccountService
	chat    *service.ChatService
	hub     *realtime.Hub
}

var (
	migrateOnce sync.Once
	migrateErr  error
)

func newStack(t *testing.T) *testStack {
	t.Helper()
	_ = godotenv.Load()
	_ = godotenv.Load(".env")
	_ = godotenv.Load("../.env")
	_ = godotenv.Load("../../.env")
	dsn := os.Getenv("POSTGRES_DSN")
	if dsn == "" {
		dsn = os.Getenv("TEST_POSTGRES_DSN")
	}
	if dsn == "" {
		t.Skip("POSTGRES_DSN not set")
	}
	// Per-test budget; do not share a short deadline with migrate.
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)

	pool, err := postgres.Connect(ctx, dsn)
	if err != nil {
		t.Fatalf("postgres: %v", err)
	}
	t.Cleanup(pool.Close)

	migDir := "migrations"
	for _, c := range []string{"migrations", "../migrations", "../../migrations"} {
		if st, err := os.Stat(c); err == nil && st.IsDir() {
			migDir = c
			break
		}
	}
	migrateOnce.Do(func() {
		mctx, mcancel := context.WithTimeout(context.Background(), 2*time.Minute)
		defer mcancel()
		migrateErr = migrate.Up(mctx, pool, migDir)
	})
	if migrateErr != nil {
		t.Fatalf("migrate: %v", migrateErr)
	}

	users := repository.NewUserRepo(pool)
	devices := repository.NewDeviceRepo(pool)
	refresh := repository.NewRefreshRepo(pool)
	profiles := repository.NewProfileRepo(pool)
	privacy := repository.NewPrivacyRepo(pool)
	blocks := repository.NewBlockRepo(pool)
	erasure := repository.NewErasureRepo(pool)
	chatRepo := repository.NewChatRepo(pool)
	hub := realtime.NewHub()
	go hub.Run()
	t.Cleanup(hub.Stop)

	auth := service.NewAuthService(users, devices, refresh, profiles, privacy, erasure, service.AuthConfig{
		JWTSecret: "test-secret-at-least-32-characters-long", AccessTTL: 15 * time.Minute,
		RefreshTTL: 24 * time.Hour, DeletionGrace: 72 * time.Hour,
	}).WithPasswordResets(repository.NewPasswordResetRepo(pool), nil)
	return &testStack{
		ctx:     ctx,
		pool:    pool,
		auth:    auth,
		account: service.NewAccountService(users, profiles, privacy, devices, blocks),
		chat:    service.NewChatService(chatRepo, users, blocks, privacy, hub, nil),
		hub:     hub,
	}
}
