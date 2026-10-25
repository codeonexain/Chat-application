package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/nats-io/nats.go"
	"github.com/redis/go-redis/v9"
	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/httpapi"
	"github.com/relay/chat/internal/platform/health"
	"github.com/relay/chat/internal/platform/logx"
	"github.com/relay/chat/internal/platform/mailer"
	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/platform/postgres"
	"github.com/relay/chat/internal/platform/queue"
	"github.com/relay/chat/internal/platform/ratelimit"
	redisx "github.com/relay/chat/internal/platform/redis"
	"github.com/relay/chat/internal/platform/wsticket"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}
	logger := logx.New(cfg.LogLevel)
	ctx := context.Background()

	db, err := postgres.Connect(ctx, cfg.PostgresDSN)
	if err != nil {
		logger.Error("postgres connect failed", "err", err)
		os.Exit(1)
	}
	defer db.Close()

	var rdb *redis.Client
	rdb, err = redisx.Connect(ctx, cfg.RedisAddr, cfg.RedisPassword, cfg.RedisDB)
	if err != nil {
		if cfg.RequireRedis {
			logger.Error("redis connect failed", "err", err)
			os.Exit(1)
		}
		logger.Warn("redis unavailable (optional)", "err", err)
		rdb = nil
	} else {
		defer rdb.Close()
	}

	var bus *queue.Bus
	bus, err = queue.Connect(cfg.NATSURL)
	if err != nil {
		if cfg.RequireNATS {
			logger.Error("nats connect failed", "err", err)
			os.Exit(1)
		}
		logger.Warn("nats unavailable (optional)", "err", err)
		bus = nil
	} else {
		defer bus.Close()
	}

	reg := health.NewRegistry(cfg.ReadinessTimeout)
	reg.Register("postgres", func(c context.Context) error { return db.Ping(c) })
	if rdb != nil {
		client := rdb
		reg.Register("redis", func(c context.Context) error { return client.Ping(c).Err() })
	}
	if bus != nil {
		b := bus
		reg.Register("nats", func(c context.Context) error {
			if b.Conn() == nil || b.Conn().Status() != nats.CONNECTED {
				return errors.New("nats disconnected")
			}
			return nil
		})
	}
	if cfg.RequireMinio {
		reg.Register("minio", func(c context.Context) error { return pingMinio(c, cfg) })
	} else if err := pingMinio(ctx, cfg); err != nil {
		logger.Warn("minio unavailable (optional)", "err", err)
	} else {
		reg.Register("minio", func(c context.Context) error { return pingMinio(c, cfg) })
	}

	hub := realtime.NewHub()
	go hub.Run()
	var presence *realtime.PresenceStore
	if rdb != nil {
		presence = realtime.NewPresenceStore(rdb)
		hub.AttachRedis(rdb)
		go realtime.RunHubBridge(context.Background(), rdb, hub, logger)
	}
	tickets := wsticket.New(2 * time.Minute)

	users := repository.NewUserRepo(db)
	devices := repository.NewDeviceRepo(db)
	refresh := repository.NewRefreshRepo(db)
	profiles := repository.NewProfileRepo(db)
	privacy := repository.NewPrivacyRepo(db)
	blocks := repository.NewBlockRepo(db)
	erasure := repository.NewErasureRepo(db)
	chatRepo := repository.NewChatRepo(db)
	mediaRepo := repository.NewMediaRepo(db)
	pushRepo := repository.NewPushRepo(db)
	e2eeRepo := repository.NewE2EERepo(db)
	statusRepo := repository.NewStatusCallRepo(db)
	groupRepo := repository.NewGroupRepo(db)
	reportRepo := repository.NewReportRepo(db)

	var store objectstore.Store
	if minioStore, err := objectstore.NewMinIO(cfg.MinioEndpoint, cfg.MinioAccessKey, cfg.MinioSecretKey, cfg.MinioBucket, cfg.MinioUseSSL); err != nil {
		if cfg.RequireMinio {
			logger.Error("minio client failed", "err", err)
			os.Exit(1)
		}
		logger.Warn("minio client unavailable", "err", err)
	} else {
		if err := minioStore.EnsureBucket(ctx); err != nil {
			if cfg.RequireMinio {
				logger.Error("minio bucket failed", "err", err)
				os.Exit(1)
			}
			logger.Warn("minio bucket unavailable", "err", err)
		} else {
			store = minioStore
		}
	}

	authSvc := service.NewAuthService(users, devices, refresh, profiles, privacy, erasure, service.AuthConfig{
		JWTSecret:     cfg.JWTSecret,
		AccessTTL:     cfg.AccessTokenTTL,
		RefreshTTL:    cfg.RefreshTokenTTL,
		DeletionGrace: cfg.AccountDeletionGrace,
	}).WithPasswordResets(repository.NewPasswordResetRepo(db), logger).
		WithDeviceLinks(repository.NewDeviceLinkRepo(db)).
		WithEmailOTP(repository.NewEmailOTPRepo(db), mailer.New(logger))
	accountSvc := service.NewAccountService(users, profiles, privacy, devices, blocks)
	pollRepo := repository.NewPollRepo(db)
	chatSvc := service.NewChatService(chatRepo, users, blocks, privacy, hub, presence).
		WithPolls(pollRepo).
		WithMedia(mediaRepo).
		WithBus(bus).
		WithGroups(groupRepo).
		WithE2EEKeys(e2eeRepo)
	publicBase := getenvPublicBase(cfg.HTTPAddr)
	mediaSvc := service.NewMediaService(mediaRepo, chatSvc, store, publicBase, logger)
	linkPreviewSvc := service.NewLinkPreviewService(repository.NewLinkPreviewRepo(db))
	pushSvc := service.NewPushService(pushRepo, logger)
	backupRepo := repository.NewBackupRepo(db)
	e2eeSvc := service.NewE2EEService(e2eeRepo, hub).
		WithChat(chatRepo).
		WithBackups(backupRepo, store, publicBase)
	statusSvc := service.NewStatusCallService(statusRepo, chatSvc, hub, bus, iceServersFromEnv())
	safetySvc := service.NewSafetyService(reportRepo, chatRepo, erasure, mediaRepo, store)
	communitySvc := service.NewCommunityService(repository.NewCommunityRepo(db), chatSvc)
	stickerSvc := service.NewStickerService(repository.NewStickerRepo(db))
	channelSvc := service.NewChannelService(repository.NewChannelRepo(db), hub)
	hiSvc := service.NewHighImpactService(
		repository.NewHighImpactRepo(db), chatSvc, statusSvc, communitySvc, channelSvc, hub,
	)
	medSvc := service.NewMediumImpactService(
		repository.NewMediumImpactRepo(db), chatSvc, statusSvc, hiSvc, hub,
	)
	polishSvc := service.NewPolishService(
		repository.NewPolishRepo(db), chatSvc, medSvc, presence, hub,
	)

	limiter := ratelimit.New(cfg.RateLimitRPS, cfg.RateLimitBurst)
	openAPI := filepath.Join(findRepoRoot(), "openapi", "openapi.yaml")

	router := httpapi.NewRouter(httpapi.Dependencies{
		Config:      cfg,
		Logger:      logger,
		Health:      reg,
		Limiter:     limiter,
		OpenAPIPath: openAPI,
		Auth:        authSvc,
		Account:     accountSvc,
		Chat:        chatSvc,
		Media:       mediaSvc,
		LinkPreview: linkPreviewSvc,
		Push:        pushSvc,
		E2EE:        e2eeSvc,
		StatusCall:  statusSvc,
		Safety:      safetySvc,
		Communities: communitySvc,
		Stickers:    stickerSvc,
		Channels:    channelSvc,
		HighImpact:   hiSvc,
		MediumImpact: medSvc,
		Polish:       polishSvc,
		Hub:          hub,
		Presence:     presence,
		Tickets:      tickets,
	})

	go func() {
		t := time.NewTicker(30 * time.Second)
		defer t.Stop()
		for range t.C {
			_, _ = hiSvc.FlushDueScheduled(context.Background())
		}
	}()

	server := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           router,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       120 * time.Second,
		WriteTimeout:      120 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	go func() {
		logger.Info("api listening", "addr", cfg.HTTPAddr, "env", cfg.AppEnv, "phase", 2)
		if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			logger.Error("listen failed", "err", err)
			os.Exit(1)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	sig := <-stop
	logger.Info("shutdown signal", "signal", sig.String())

	reg.SetDraining(true)
	shutdownCtx, cancel := context.WithTimeout(context.Background(), cfg.ShutdownTimeout)
	defer cancel()
	if err := server.Shutdown(shutdownCtx); err != nil {
		logger.Error("graceful shutdown failed", "err", err)
		os.Exit(1)
	}
	logger.Info("api stopped")
}

func findRepoRoot() string {
	if _, err := os.Stat("openapi/openapi.yaml"); err == nil {
		return "."
	}
	if _, err := os.Stat("backend/openapi/openapi.yaml"); err == nil {
		return "backend"
	}
	return "."
}

func getenvPublicBase(httpAddr string) string {
	if v := os.Getenv("API_PUBLIC_BASE"); v != "" {
		return strings.TrimRight(v, "/")
	}
	if httpAddr != "" && httpAddr[0] == ':' {
		return "http://localhost" + httpAddr
	}
	return "http://localhost" + httpAddr
}

func iceServersFromEnv() []service.ICEServer {
	// Always offer a public STUN so WebRTC can connect on LAN/public nets.
	out := []service.ICEServer{{
		URLs: []string{"stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"},
	}}
	urls := os.Getenv("TURN_URLS")
	if urls == "" {
		return out
	}
	parts := strings.Split(urls, ",")
	turnURLs := make([]string, 0, len(parts))
	for _, p := range parts {
		p = strings.TrimSpace(p)
		if p != "" {
			turnURLs = append(turnURLs, p)
		}
	}
	if len(turnURLs) == 0 {
		return out
	}
	return append(out, service.ICEServer{
		URLs:       turnURLs,
		Username:   os.Getenv("TURN_USERNAME"),
		Credential: os.Getenv("TURN_CREDENTIAL"),
	})
}
