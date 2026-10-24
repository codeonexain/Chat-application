package main

import (
	"context"
	"encoding/json"
	"log"
	"log/slog"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/nats-io/nats.go"
	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/platform/postgres"
	"github.com/relay/chat/internal/platform/push"
	"github.com/relay/chat/internal/platform/queue"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}
	logger := slog.Default()
	ctx := context.Background()

	db, err := postgres.Connect(ctx, cfg.PostgresDSN)
	if err != nil {
		log.Fatalf("postgres: %v", err)
	}
	defer db.Close()

	bus, err := queue.Connect(cfg.NATSURL)
	if err != nil {
		log.Fatalf("nats: %v", err)
	}
	defer bus.Close()

	pushRepo := repository.NewPushRepo(db)
	reportRepo := repository.NewReportRepo(db)
	chatRepo := repository.NewChatRepo(db)
	mediaRepo := repository.NewMediaRepo(db)
	erasure := repository.NewErasureRepo(db)

	var store objectstore.Store
	if minioStore, err := objectstore.NewMinIO(cfg.MinioEndpoint, cfg.MinioAccessKey, cfg.MinioSecretKey, cfg.MinioBucket, cfg.MinioUseSSL); err == nil {
		_ = minioStore.EnsureBucket(ctx)
		store = minioStore
	}
	mediaSvc := service.NewMediaService(mediaRepo, nil, store, "http://localhost"+cfg.HTTPAddr, logger)
	safetySvc := service.NewSafetyService(reportRepo, chatRepo, erasure, mediaRepo, store)
	sender := push.NewFCMFromEnv(logger)

	_, err = bus.Subscribe(queue.SubjectMessageDelivered, "worker-delivered", func(msg *nats.Msg) {
		slog.Info("job: message.delivered", "bytes", len(msg.Data))
		_ = msg.Ack()
	})
	if err != nil {
		log.Fatalf("subscribe delivered: %v", err)
	}

	_, err = bus.Subscribe(queue.SubjectPushNotify, "worker-push", func(msg *nats.Msg) {
		var job push.Job
		if err := json.Unmarshal(msg.Data, &job); err != nil {
			_ = msg.Ack()
			return
		}
		tokens, err := pushRepo.TokensForUsers(ctx, []string{job.UserID})
		if err != nil {
			_ = msg.Nak()
			return
		}
		for _, t := range tokens {
			token := push.Token{UserID: t.UserID, DeviceID: t.DeviceID, Provider: t.Provider, Token: t.Token}
			if err := sender.Send(ctx, token, job); err != nil {
				_ = reportRepo.LogPush(ctx, t.UserID, t.DeviceID, t.Provider, job.MessageID, "error", err.Error())
				if t.Provider == "fcm" {
					_ = pushRepo.DeleteByToken(ctx, t.Token)
				}
				continue
			}
			_ = reportRepo.LogPush(ctx, t.UserID, t.DeviceID, t.Provider, job.MessageID, "sent", "")
		}
		_ = msg.Ack()
	})
	if err != nil {
		log.Fatalf("subscribe push: %v", err)
	}

	_, err = bus.Subscribe(queue.SubjectSearchIndex, "worker-search", func(msg *nats.Msg) {
		slog.Info("job: search.index", "bytes", len(msg.Data))
		_ = msg.Ack()
	})
	if err != nil {
		log.Fatalf("subscribe search: %v", err)
	}

	go func() {
		ticker := time.NewTicker(60 * time.Second)
		defer ticker.Stop()
		for range ticker.C {
			if n, err := chatRepo.DeleteExpiredMessages(ctx, time.Now().UTC(), 200); err == nil && n > 0 {
				slog.Info("ttl deleted messages", "count", n)
			}
			if n, err := mediaSvc.GC(ctx); err == nil && n > 0 {
				slog.Info("media gc", "count", n)
			}
			if n, err := safetySvc.ProcessErasureJobs(ctx, 10); err == nil && n > 0 {
				slog.Info("erasure jobs processed", "count", n)
			}
		}
	}()

	slog.Info("worker listening for background jobs")

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop
	slog.Info("worker stopped")
}
