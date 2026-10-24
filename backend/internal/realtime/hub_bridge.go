package realtime

import (
	"context"
	"encoding/json"
	"log/slog"

	"github.com/google/uuid"
	"github.com/redis/go-redis/v9"
)

const HubFanoutChannel = "relay:hub:fanout"

var instanceID = uuid.NewString()

type hubFanoutMsg struct {
	Origin  string   `json:"origin"`
	UserIDs []string `json:"user_ids"`
	Data    []byte   `json:"data"`
}

// AttachRedis enables cross-node fan-out for this hub.
func (h *Hub) AttachRedis(rdb *redis.Client) {
	h.mu.Lock()
	h.rdb = rdb
	h.mu.Unlock()
}

func PublishFanout(ctx context.Context, rdb *redis.Client, userIDs []string, data []byte) error {
	if rdb == nil {
		return nil
	}
	raw, err := json.Marshal(hubFanoutMsg{Origin: instanceID, UserIDs: userIDs, Data: data})
	if err != nil {
		return err
	}
	return rdb.Publish(ctx, HubFanoutChannel, raw).Err()
}

// RunHubBridge subscribes to Redis and delivers remote events to the local hub.
func RunHubBridge(ctx context.Context, rdb *redis.Client, hub *Hub, logger *slog.Logger) {
	if rdb == nil || hub == nil {
		return
	}
	sub := rdb.Subscribe(ctx, HubFanoutChannel)
	ch := sub.Channel()
	for {
		select {
		case <-ctx.Done():
			_ = sub.Close()
			return
		case msg, ok := <-ch:
			if !ok {
				return
			}
			var m hubFanoutMsg
			if err := json.Unmarshal([]byte(msg.Payload), &m); err != nil {
				if logger != nil {
					logger.Warn("hub bridge decode failed", "err", err)
				}
				continue
			}
			if m.Origin == instanceID {
				continue
			}
			hub.DeliverLocal(m.UserIDs, m.Data)
		}
	}
}
