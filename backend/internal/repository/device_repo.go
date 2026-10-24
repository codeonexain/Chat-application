package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

var (
	ErrNotFound = errors.New("not found")
	ErrConflict = errors.New("conflict")
)

type DeviceRepo struct {
	db *pgxpool.Pool
}

func NewDeviceRepo(db *pgxpool.Pool) *DeviceRepo {
	return &DeviceRepo{db: db}
}

func (r *DeviceRepo) Create(ctx context.Context, d domain.Device) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO devices (id, user_id, platform, device_name, app_version, status, last_seen_at, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, d.ID, d.UserID, d.Platform, d.DeviceName, d.AppVersion, d.Status, d.LastSeenAt, d.CreatedAt)
	return err
}

func (r *DeviceRepo) ByID(ctx context.Context, id string) (domain.Device, error) {
	var d domain.Device
	err := r.db.QueryRow(ctx, `
		SELECT id, user_id, platform, device_name, app_version, status, last_seen_at, created_at, revoked_at
		FROM devices WHERE id = $1
	`, id).Scan(&d.ID, &d.UserID, &d.Platform, &d.DeviceName, &d.AppVersion, &d.Status, &d.LastSeenAt, &d.CreatedAt, &d.RevokedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Device{}, ErrNotFound
	}
	return d, err
}

func (r *DeviceRepo) ListActive(ctx context.Context, userID string) ([]domain.Device, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, user_id, platform, device_name, app_version, status, last_seen_at, created_at, revoked_at
		FROM devices WHERE user_id = $1 AND status = 'active'
		ORDER BY last_seen_at DESC
		LIMIT 50
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Device, 0)
	for rows.Next() {
		var d domain.Device
		if err := rows.Scan(&d.ID, &d.UserID, &d.Platform, &d.DeviceName, &d.AppVersion, &d.Status, &d.LastSeenAt, &d.CreatedAt, &d.RevokedAt); err != nil {
			return nil, err
		}
		out = append(out, d)
	}
	return out, rows.Err()
}

func (r *DeviceRepo) Touch(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `UPDATE devices SET last_seen_at = $2 WHERE id = $1`, id, time.Now().UTC())
	return err
}

func (r *DeviceRepo) Revoke(ctx context.Context, id, userID string) error {
	now := time.Now().UTC()
	tag, err := r.db.Exec(ctx, `
		UPDATE devices SET status = 'revoked', revoked_at = $3
		WHERE id = $1 AND user_id = $2 AND status = 'active'
	`, id, userID, now)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *DeviceRepo) RevokeAll(ctx context.Context, userID string) error {
	now := time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE devices SET status = 'revoked', revoked_at = $2
		WHERE user_id = $1 AND status = 'active'
	`, userID, now)
	return err
}
