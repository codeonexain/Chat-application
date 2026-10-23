package queue

import (
	"fmt"
	"time"

	"github.com/nats-io/nats.go"
)

const (
	SubjectMessageDelivered = "relay.messages.delivered"
	SubjectPushNotify       = "relay.notify.push"
	SubjectSearchIndex      = "relay.search.index"
)

type Bus struct {
	nc *nats.Conn
	js nats.JetStreamContext
}

func Connect(url string) (*Bus, error) {
	nc, err := nats.Connect(
		url,
		nats.Name("relay-backend"),
		nats.Timeout(5*time.Second),
		nats.MaxReconnects(-1),
	)
	if err != nil {
		return nil, fmt.Errorf("connect nats: %w", err)
	}

	js, err := nc.JetStream()
	if err != nil {
		nc.Close()
		return nil, fmt.Errorf("jetstream: %w", err)
	}

	bus := &Bus{nc: nc, js: js}
	if err := bus.ensureStreams(); err != nil {
		nc.Close()
		return nil, err
	}
	return bus, nil
}

func (b *Bus) ensureStreams() error {
	if _, err := b.js.StreamInfo("RELAY_WORK"); err == nil {
		return nil
	}
	_, err := b.js.AddStream(&nats.StreamConfig{
		Name:     "RELAY_WORK",
		Subjects: []string{"relay.>"},
		Storage:  nats.FileStorage,
	})
	return err
}

func (b *Bus) Publish(subject string, payload []byte) error {
	_, err := b.js.Publish(subject, payload)
	return err
}

func (b *Bus) Subscribe(subject, durable string, handler nats.MsgHandler) (*nats.Subscription, error) {
	return b.js.Subscribe(subject, handler, nats.Durable(durable), nats.ManualAck())
}

func (b *Bus) Close() {
	if b.nc != nil {
		b.nc.Drain()
	}
}

func (b *Bus) Conn() *nats.Conn { return b.nc }
