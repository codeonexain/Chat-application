package realtime

import (
	"context"
	"fmt"
	"time"

	goredis "github.com/redis/go-redis/v9"
)

const presenceTTL = 45 * time.Second

// PresenceStore keeps ephemeral online/typing state in Redis.
type PresenceStore struct {
	rdb *goredis.Client
}

func NewPresenceStore(rdb *goredis.Client) *PresenceStore {
	return &PresenceStore{rdb: rdb}
}

func (p *PresenceStore) SetOnline(ctx context.Context, userID string) error {
	key := fmt.Sprintf("presence:online:%s", userID)
	return p.rdb.Set(ctx, key, "1", presenceTTL).Err()
}

func (p *PresenceStore) Heartbeat(ctx context.Context, userID string) error {
	return p.SetOnline(ctx, userID)
}

func (p *PresenceStore) SetTyping(ctx context.Context, conversationID, userID string) error {
	key := fmt.Sprintf("presence:typing:%s:%s", conversationID, userID)
	return p.rdb.Set(ctx, key, "1", 5*time.Second).Err()
}

func (p *PresenceStore) IsOnline(ctx context.Context, userID string) (bool, error) {
	n, err := p.rdb.Exists(ctx, fmt.Sprintf("presence:online:%s", userID)).Result()
	return n > 0, err
}
