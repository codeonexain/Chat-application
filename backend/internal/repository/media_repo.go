package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type MediaRepo struct{ db *pgxpool.Pool }

func NewMediaRepo(db *pgxpool.Pool) *MediaRepo { return &MediaRepo{db: db} }

func (r *MediaRepo) Create(ctx context.Context, m domain.MediaObject) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO media_objects (id, owner_user_id, storage_key, content_type, byte_size, status, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7)
	`, m.ID, m.OwnerUserID, m.StorageKey, m.ContentType, m.ByteSize, m.Status, m.CreatedAt)
	return err
}

func (r *MediaRepo) ByID(ctx context.Context, id string) (domain.MediaObject, error) {
	var m domain.MediaObject
	err := r.db.QueryRow(ctx, `
		SELECT id, owner_user_id, storage_key, content_type, byte_size, status, created_at
		FROM media_objects WHERE id = $1
	`, id).Scan(&m.ID, &m.OwnerUserID, &m.StorageKey, &m.ContentType, &m.ByteSize, &m.Status, &m.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.MediaObject{}, ErrNotFound
	}
	return m, err
}

func (r *MediaRepo) MarkUploaded(ctx context.Context, id, ownerID string, size int64) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE media_objects SET status = 'uploaded', byte_size = $3
		WHERE id = $1 AND owner_user_id = $2 AND status = 'pending'
	`, id, ownerID, size)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *MediaRepo) MarkAttached(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `UPDATE media_objects SET status = 'attached' WHERE id = $1`, id)
	return err
}

func NewPendingMedia(id, owner, contentType, key string) domain.MediaObject {
	return domain.MediaObject{
		ID: id, OwnerUserID: owner, StorageKey: key, ContentType: contentType,
		Status: "pending", CreatedAt: time.Now().UTC(),
	}
}
