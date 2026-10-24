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
		INSERT INTO media_objects (id, owner_user_id, storage_key, content_type, byte_size, sha256, status, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, m.ID, m.OwnerUserID, m.StorageKey, m.ContentType, m.ByteSize, nullIfEmpty(m.SHA256), m.Status, m.CreatedAt)
	return err
}

func nullIfEmpty(s string) any {
	if s == "" {
		return nil
	}
	return s
}

func (r *MediaRepo) ByID(ctx context.Context, id string) (domain.MediaObject, error) {
	var m domain.MediaObject
	var sha *string
	err := r.db.QueryRow(ctx, `
		SELECT id, owner_user_id, storage_key, content_type, byte_size, sha256, status, created_at
		FROM media_objects WHERE id = $1
	`, id).Scan(&m.ID, &m.OwnerUserID, &m.StorageKey, &m.ContentType, &m.ByteSize, &sha, &m.Status, &m.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.MediaObject{}, ErrNotFound
	}
	if sha != nil {
		m.SHA256 = *sha
	}
	return m, err
}

func (r *MediaRepo) FindByOwnerSHA(ctx context.Context, ownerID, sha string) (domain.MediaObject, error) {
	var m domain.MediaObject
	var shaPtr *string
	err := r.db.QueryRow(ctx, `
		SELECT id, owner_user_id, storage_key, content_type, byte_size, sha256, status, created_at
		FROM media_objects
		WHERE owner_user_id = $1 AND sha256 = $2 AND status IN ('uploaded', 'attached')
		ORDER BY created_at DESC
		LIMIT 1
	`, ownerID, sha).Scan(&m.ID, &m.OwnerUserID, &m.StorageKey, &m.ContentType, &m.ByteSize, &shaPtr, &m.Status, &m.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.MediaObject{}, ErrNotFound
	}
	if shaPtr != nil {
		m.SHA256 = *shaPtr
	}
	return m, err
}

func (r *MediaRepo) MarkUploaded(ctx context.Context, id, ownerID string, size int64) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE media_objects SET status = 'uploaded', byte_size = $3
		WHERE id = $1 AND owner_user_id = $2 AND status IN ('pending', 'uploaded')
	`, id, ownerID, size)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *MediaRepo) ReuseStorageKey(ctx context.Context, id, storageKey string, size int64, sha string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE media_objects SET storage_key = $2, byte_size = $3, sha256 = $4
		WHERE id = $1
	`, id, storageKey, size, nullIfEmpty(sha))
	return err
}

func (r *MediaRepo) MarkUploadedWithHash(ctx context.Context, id, ownerID string, size int64, sha string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE media_objects SET status = 'uploaded', byte_size = $3, sha256 = $4
		WHERE id = $1 AND owner_user_id = $2 AND status IN ('pending', 'uploaded')
	`, id, ownerID, size, nullIfEmpty(sha))
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *MediaRepo) SetByteSize(ctx context.Context, id string, size int64) error {
	_, err := r.db.Exec(ctx, `UPDATE media_objects SET byte_size = $2 WHERE id = $1`, id, size)
	return err
}

func (r *MediaRepo) MarkAttached(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE media_objects SET status = 'attached'
		WHERE id = $1 AND status IN ('uploaded', 'attached')
	`, id)
	return err
}

func (r *MediaRepo) MarkOrphaned(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE media_objects SET status = 'orphaned'
		WHERE id = $1 AND status IN ('uploaded', 'attached', 'orphaned')
	`, id)
	return err
}

func (r *MediaRepo) RefCount(ctx context.Context, mediaID string) (int, error) {
	var n int
	err := r.db.QueryRow(ctx, `
		SELECT COUNT(*) FROM messages WHERE media_id = $1 AND deleted_for_everyone_at IS NULL
	`, mediaID).Scan(&n)
	return n, err
}

func (r *MediaRepo) CanAccess(ctx context.Context, mediaID, userID string) (bool, error) {
	var ok bool
	err := r.db.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM media_objects m
			WHERE m.id = $1 AND m.owner_user_id = $2 AND m.status <> 'deleted'
		) OR EXISTS (
			SELECT 1 FROM messages msg
			JOIN conversation_members cm ON cm.conversation_id = msg.conversation_id
			WHERE msg.media_id = $1 AND cm.user_id = $2
			  AND msg.deleted_for_everyone_at IS NULL
		)
	`, mediaID, userID).Scan(&ok)
	return ok, err
}

func (r *MediaRepo) ListPendingOlderThan(ctx context.Context, olderThan time.Time, limit int) ([]domain.MediaObject, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, owner_user_id, storage_key, content_type, byte_size, COALESCE(sha256, ''), status, created_at
		FROM media_objects
		WHERE status = 'pending' AND created_at < $1
		ORDER BY created_at ASC
		LIMIT $2
	`, olderThan, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanMediaRows(rows)
}

func (r *MediaRepo) ListUnattachedUploaded(ctx context.Context, olderThan time.Time, limit int) ([]domain.MediaObject, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, owner_user_id, storage_key, content_type, byte_size, COALESCE(sha256, ''), status, created_at
		FROM media_objects
		WHERE status = 'uploaded' AND created_at < $1
		  AND NOT EXISTS (SELECT 1 FROM messages msg WHERE msg.media_id = media_objects.id AND msg.deleted_for_everyone_at IS NULL)
		ORDER BY created_at ASC
		LIMIT $2
	`, olderThan, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanMediaRows(rows)
}

func (r *MediaRepo) ListOrphaned(ctx context.Context, limit int) ([]domain.MediaObject, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, owner_user_id, storage_key, content_type, byte_size, COALESCE(sha256, ''), status, created_at
		FROM media_objects
		WHERE status = 'orphaned'
		ORDER BY created_at ASC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanMediaRows(rows)
}

func (r *MediaRepo) MarkDeleted(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `UPDATE media_objects SET status = 'deleted' WHERE id = $1`, id)
	return err
}

func (r *MediaRepo) MediaBytesUsed(ctx context.Context, userID string) (int64, error) {
	var n int64
	err := r.db.QueryRow(ctx, `SELECT COALESCE(media_bytes_used, 0) FROM users WHERE id = $1`, userID).Scan(&n)
	return n, err
}

func (r *MediaRepo) AddMediaBytesUsed(ctx context.Context, userID string, delta int64) error {
	_, err := r.db.Exec(ctx, `
		UPDATE users SET media_bytes_used = GREATEST(0, COALESCE(media_bytes_used, 0) + $2)
		WHERE id = $1
	`, userID, delta)
	return err
}

func (r *MediaRepo) StorageKeysForUser(ctx context.Context, userID string) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		SELECT storage_key FROM media_objects WHERE owner_user_id = $1 AND status <> 'deleted'
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var keys []string
	for rows.Next() {
		var k string
		if err := rows.Scan(&k); err != nil {
			return nil, err
		}
		keys = append(keys, k)
	}
	return keys, rows.Err()
}

func scanMediaRows(rows pgx.Rows) ([]domain.MediaObject, error) {
	out := make([]domain.MediaObject, 0)
	for rows.Next() {
		var m domain.MediaObject
		if err := rows.Scan(&m.ID, &m.OwnerUserID, &m.StorageKey, &m.ContentType, &m.ByteSize, &m.SHA256, &m.Status, &m.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func NewPendingMedia(id, owner, contentType, key string) domain.MediaObject {
	return domain.MediaObject{
		ID: id, OwnerUserID: owner, StorageKey: key, ContentType: contentType,
		Status: "pending", CreatedAt: time.Now().UTC(),
	}
}
