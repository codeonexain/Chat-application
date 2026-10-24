package repository

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type EncryptedBackup struct {
	ID          string    `json:"id"`
	UserID      string    `json:"user_id"`
	DeviceID    *string   `json:"device_id,omitempty"`
	StorageKey  string    `json:"storage_key"`
	ByteSize    int64     `json:"byte_size"`
	ContentType string    `json:"content_type"`
	Label       string    `json:"label"`
	CreatedAt   time.Time `json:"created_at"`
	UploadURL   string    `json:"upload_url,omitempty"`
	DownloadURL string    `json:"download_url,omitempty"`
}

type BackupRepo struct{ db *pgxpool.Pool }

func NewBackupRepo(db *pgxpool.Pool) *BackupRepo { return &BackupRepo{db: db} }

func (r *BackupRepo) Create(ctx context.Context, b EncryptedBackup) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO encrypted_backups (id, user_id, device_id, storage_key, byte_size, content_type, label, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, b.ID, b.UserID, b.DeviceID, b.StorageKey, b.ByteSize, b.ContentType, b.Label, b.CreatedAt)
	return err
}

func (r *BackupRepo) ByID(ctx context.Context, id, userID string) (EncryptedBackup, error) {
	var b EncryptedBackup
	err := r.db.QueryRow(ctx, `
		SELECT id::text, user_id::text, device_id::text, storage_key, byte_size, content_type, label, created_at
		FROM encrypted_backups WHERE id = $1 AND user_id = $2
	`, id, userID).Scan(&b.ID, &b.UserID, &b.DeviceID, &b.StorageKey, &b.ByteSize, &b.ContentType, &b.Label, &b.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return EncryptedBackup{}, ErrNotFound
	}
	return b, err
}

func (r *BackupRepo) Latest(ctx context.Context, userID string) (EncryptedBackup, error) {
	var b EncryptedBackup
	err := r.db.QueryRow(ctx, `
		SELECT id::text, user_id::text, device_id::text, storage_key, byte_size, content_type, label, created_at
		FROM encrypted_backups WHERE user_id = $1
		ORDER BY created_at DESC LIMIT 1
	`, userID).Scan(&b.ID, &b.UserID, &b.DeviceID, &b.StorageKey, &b.ByteSize, &b.ContentType, &b.Label, &b.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return EncryptedBackup{}, ErrNotFound
	}
	return b, err
}

func (r *BackupRepo) List(ctx context.Context, userID string, limit int) ([]EncryptedBackup, error) {
	if limit <= 0 || limit > 50 {
		limit = 20
	}
	rows, err := r.db.Query(ctx, `
		SELECT id::text, user_id::text, device_id::text, storage_key, byte_size, content_type, label, created_at
		FROM encrypted_backups WHERE user_id = $1
		ORDER BY created_at DESC LIMIT $2
	`, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]EncryptedBackup, 0)
	for rows.Next() {
		var b EncryptedBackup
		if err := rows.Scan(&b.ID, &b.UserID, &b.DeviceID, &b.StorageKey, &b.ByteSize, &b.ContentType, &b.Label, &b.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, b)
	}
	return out, rows.Err()
}

func (r *BackupRepo) UpdateSize(ctx context.Context, id string, size int64) error {
	_, err := r.db.Exec(ctx, `UPDATE encrypted_backups SET byte_size = $2 WHERE id = $1`, id, size)
	return err
}

func NewPendingBackup(userID string, deviceID *string, key, contentType, label string) EncryptedBackup {
	return EncryptedBackup{
		ID: uuid.NewString(), UserID: userID, DeviceID: deviceID, StorageKey: key,
		ContentType: contentType, Label: label, CreatedAt: time.Now().UTC(),
	}
}
