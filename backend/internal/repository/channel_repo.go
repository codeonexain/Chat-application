package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type ChannelRepo struct {
	db *pgxpool.Pool
}

func NewChannelRepo(db *pgxpool.Pool) *ChannelRepo {
	return &ChannelRepo{db: db}
}

func (r *ChannelRepo) Create(ctx context.Context, c domain.Channel) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	_, err = tx.Exec(ctx, `
		INSERT INTO channels (id, owner_id, name, handle, description, created_at)
		VALUES ($1,$2,$3,$4,$5,$6)
	`, c.ID, c.OwnerID, c.Name, c.Handle, c.Description, c.CreatedAt)
	if err != nil {
		return err
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO channel_followers (channel_id, user_id, followed_at)
		VALUES ($1,$2,$3)
	`, c.ID, c.OwnerID, c.CreatedAt)
	if err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (r *ChannelRepo) ByID(ctx context.Context, id string) (domain.Channel, error) {
	var c domain.Channel
	err := r.db.QueryRow(ctx, `
		SELECT id, owner_id::text, name, handle, description, created_at,
			(SELECT COUNT(*) FROM channel_followers f WHERE f.channel_id = channels.id)
		FROM channels WHERE id = $1
	`, id).Scan(&c.ID, &c.OwnerID, &c.Name, &c.Handle, &c.Description, &c.CreatedAt, &c.FollowerCount)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Channel{}, ErrNotFound
	}
	return c, err
}

func (r *ChannelRepo) ByHandle(ctx context.Context, handle string) (domain.Channel, error) {
	var c domain.Channel
	err := r.db.QueryRow(ctx, `
		SELECT id, owner_id::text, name, handle, description, created_at,
			(SELECT COUNT(*) FROM channel_followers f WHERE f.channel_id = channels.id)
		FROM channels WHERE handle = $1
	`, handle).Scan(&c.ID, &c.OwnerID, &c.Name, &c.Handle, &c.Description, &c.CreatedAt, &c.FollowerCount)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Channel{}, ErrNotFound
	}
	return c, err
}

func (r *ChannelRepo) ListDiscover(ctx context.Context, q string, limit int) ([]domain.Channel, error) {
	if limit <= 0 || limit > 50 {
		limit = 30
	}
	rows, err := r.db.Query(ctx, `
		SELECT id, owner_id::text, name, handle, description, created_at,
			(SELECT COUNT(*) FROM channel_followers f WHERE f.channel_id = c.id)
		FROM channels c
		WHERE ($1 = '' OR name ILIKE '%' || $1 || '%' OR handle ILIKE '%' || $1 || '%')
		ORDER BY created_at DESC
		LIMIT $2
	`, q, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanChannels(rows)
}

func (r *ChannelRepo) ListFollowing(ctx context.Context, userID string) ([]domain.Channel, error) {
	rows, err := r.db.Query(ctx, `
		SELECT c.id, c.owner_id::text, c.name, c.handle, c.description, c.created_at,
			(SELECT COUNT(*) FROM channel_followers f WHERE f.channel_id = c.id)
		FROM channels c
		JOIN channel_followers cf ON cf.channel_id = c.id AND cf.user_id = $1
		ORDER BY cf.followed_at DESC
		LIMIT 100
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanChannels(rows)
}

func (r *ChannelRepo) Follow(ctx context.Context, channelID, userID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO channel_followers (channel_id, user_id, followed_at)
		VALUES ($1,$2,$3)
		ON CONFLICT DO NOTHING
	`, channelID, userID, time.Now().UTC())
	return err
}

func (r *ChannelRepo) Unfollow(ctx context.Context, channelID, userID string) error {
	_, err := r.db.Exec(ctx, `
		DELETE FROM channel_followers
		WHERE channel_id = $1 AND user_id = $2
		  AND user_id <> (SELECT owner_id FROM channels WHERE id = $1)
	`, channelID, userID)
	return err
}

func (r *ChannelRepo) IsFollowing(ctx context.Context, channelID, userID string) (bool, error) {
	var n int
	err := r.db.QueryRow(ctx, `
		SELECT COUNT(*) FROM channel_followers WHERE channel_id = $1 AND user_id = $2
	`, channelID, userID).Scan(&n)
	return n > 0, err
}

func (r *ChannelRepo) CreatePost(ctx context.Context, p domain.ChannelPost) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO channel_posts (id, channel_id, author_id, body, media_id, created_at)
		VALUES ($1,$2,$3,$4,$5,$6)
	`, p.ID, p.ChannelID, p.AuthorID, p.Body, p.MediaID, p.CreatedAt)
	return err
}

func (r *ChannelRepo) ListPosts(ctx context.Context, channelID string, limit int) ([]domain.ChannelPost, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	rows, err := r.db.Query(ctx, `
		SELECT id, channel_id::text, author_id::text, body, media_id, created_at
		FROM channel_posts WHERE channel_id = $1
		ORDER BY created_at DESC
		LIMIT $2
	`, channelID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ChannelPost, 0)
	for rows.Next() {
		var p domain.ChannelPost
		if err := rows.Scan(&p.ID, &p.ChannelID, &p.AuthorID, &p.Body, &p.MediaID, &p.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (r *ChannelRepo) FollowerIDs(ctx context.Context, channelID string) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		SELECT user_id::text FROM channel_followers WHERE channel_id = $1
	`, channelID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]string, 0)
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

func scanChannels(rows pgx.Rows) ([]domain.Channel, error) {
	out := make([]domain.Channel, 0)
	for rows.Next() {
		var c domain.Channel
		if err := rows.Scan(&c.ID, &c.OwnerID, &c.Name, &c.Handle, &c.Description, &c.CreatedAt, &c.FollowerCount); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}
