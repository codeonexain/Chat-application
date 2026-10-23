package main

import (
	"log"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"github.com/nats-io/nats.go"
	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/queue"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}

	bus, err := queue.Connect(cfg.NATSURL)
	if err != nil {
		log.Fatalf("nats: %v", err)
	}
	defer bus.Close()

	_, err = bus.Subscribe(queue.SubjectMessageDelivered, "worker-delivered", func(msg *nats.Msg) {
		slog.Info("job: message.delivered", "bytes", len(msg.Data))
		_ = msg.Ack()
	})
	if err != nil {
		log.Fatalf("subscribe delivered: %v", err)
	}

	_, err = bus.Subscribe(queue.SubjectPushNotify, "worker-push", func(msg *nats.Msg) {
		slog.Info("job: notify.push", "bytes", len(msg.Data))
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

	slog.Info("worker listening for background jobs")

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop
	slog.Info("worker stopped")
}
