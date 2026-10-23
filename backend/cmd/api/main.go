package main

import (
	"context"
	"log"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/httpapi"
	"github.com/relay/chat/internal/platform/postgres"
	"github.com/relay/chat/internal/platform/queue"
	redisx "github.com/relay/chat/internal/platform/redis"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}

	ctx := context.Background()

	db, err := postgres.Connect(ctx, cfg.PostgresDSN)
	if err != nil {
		log.Fatalf("postgres: %v", err)
	}
	defer db.Close()

	rdb, err := redisx.Connect(ctx, cfg.RedisAddr, cfg.RedisPassword, cfg.RedisDB)
	if err != nil {
		log.Fatalf("redis: %v", err)
	}
	defer rdb.Close()

	bus, err := queue.Connect(cfg.NATSURL)
	if err != nil {
		log.Fatalf("nats: %v", err)
	}
	defer bus.Close()

	hub := realtime.NewHub()
	go hub.Run()
	presence := realtime.NewPresenceStore(rdb)

	users := repository.NewUserRepo(db)
	messages := repository.NewMessageRepo(db)
	authSvc := service.NewAuthService(users, cfg.JWTSecret)
	chatSvc := service.NewChatService(messages, hub, bus)

	router := httpapi.NewRouter(httpapi.Dependencies{
		Auth:       authSvc,
		Chat:       chatSvc,
		Hub:        hub,
		Presence:   presence,
		WSOrigin:   cfg.WSAllowOrigin,
	})

	server := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           router,
		ReadHeaderTimeout: 5 * time.Second,
	}

	go func() {
		slog.Info("api listening", "addr", cfg.HTTPAddr)
		if err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("listen: %v", err)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	_ = server.Shutdown(shutdownCtx)
	slog.Info("api stopped")
}
