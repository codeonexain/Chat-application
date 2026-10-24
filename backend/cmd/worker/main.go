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
	pushJobs := repository.NewPushJobRepo(db)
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
	sender := push.NewFromEnv(logger)

	dispatchPush := func(ctx context.Context, job push.Job) {
		tokens, err := pushRepo.TokensForUsers(ctx, []string{job.UserID})
		if err != nil {
			_ = pushJobs.Enqueue(ctx, job.UserID, nil, "", job, push.BackoffForAttempt(1), 1, err.Error())
			return
		}
		if len(tokens) == 0 {
			return
		}
		for _, t := range tokens {
			token := push.Token{UserID: t.UserID, DeviceID: t.DeviceID, Provider: t.Provider, Token: t.Token}
			if err := sender.Send(ctx, token, job); err != nil {
				_ = reportRepo.LogPush(ctx, t.UserID, t.DeviceID, t.Provider, job.MessageID, "error", err.Error())
				if push.IsInvalidToken(err) {
					_ = pushRepo.DeleteByToken(ctx, t.Token)
					continue
				}
				dev := t.DeviceID
				_ = pushJobs.Enqueue(ctx, t.UserID, &dev, t.Provider, job, push.BackoffForAttempt(1), 1, err.Error())
				continue
			}
			_ = reportRepo.LogPush(ctx, t.UserID, t.DeviceID, t.Provider, job.MessageID, "sent", "")
		}
	}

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
		dispatchPush(ctx, job)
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
			if due, err := pushJobs.ListDue(ctx, 50); err == nil {
				for _, j := range due {
					var job push.Job
					if err := json.Unmarshal(j.Payload, &job); err != nil {
						_ = pushJobs.MarkRetryOrDLQ(ctx, j.ID, repository.MaxPushAttempts, "bad payload", 0)
						continue
					}
					tokens, err := pushRepo.TokensForUsers(ctx, []string{j.UserID})
					if err != nil {
						_ = pushJobs.MarkRetryOrDLQ(ctx, j.ID, j.Attempts+1, err.Error(), push.BackoffForAttempt(j.Attempts+1))
						continue
					}
					okAny := false
					lastErr := ""
					for _, t := range tokens {
						if j.DeviceID != nil && *j.DeviceID != "" && t.DeviceID != *j.DeviceID {
							continue
						}
						token := push.Token{UserID: t.UserID, DeviceID: t.DeviceID, Provider: t.Provider, Token: t.Token}
						if err := sender.Send(ctx, token, job); err != nil {
							lastErr = err.Error()
							_ = reportRepo.LogPush(ctx, t.UserID, t.DeviceID, t.Provider, job.MessageID, "error", lastErr)
							if push.IsInvalidToken(err) {
								_ = pushRepo.DeleteByToken(ctx, t.Token)
							}
							continue
						}
						okAny = true
						_ = reportRepo.LogPush(ctx, t.UserID, t.DeviceID, t.Provider, job.MessageID, "sent", "")
					}
					if okAny {
						_ = pushJobs.MarkSent(ctx, j.ID)
					} else {
						_ = pushJobs.MarkRetryOrDLQ(ctx, j.ID, j.Attempts+1, lastErr, push.BackoffForAttempt(j.Attempts+1))
					}
				}
			}
			if n, err := pushJobs.DeleteStaleTokens(ctx, 90*24*time.Hour); err == nil && n > 0 {
				slog.Info("stale push tokens purged", "count", n)
			}
		}
	}()

	slog.Info("worker listening for background jobs")

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop
	slog.Info("worker stopped")
}
