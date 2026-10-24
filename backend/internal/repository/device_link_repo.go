package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type DeviceLinkRepo struct {
	db *pgxpool.Pool
}

func NewDeviceLinkRepo(db *pgxpool.Pool) *DeviceLinkRepo {
	return &DeviceLinkRepo{db: db}
}

func (r *DeviceLinkRepo) Create(ctx context.Context, code, userID string, deviceID *string, expiresAt time.Time) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO device_link_codes (code, user_id, created_by_device_id, expires_at, created_at)
		VALUES ($1,$2,$3,$4,$5)
	`, code, userID, deviceID, expiresAt, time.Now().UTC())
	return err
}

func (r *DeviceLinkRepo) Consume(ctx context.Context, code string) (userID string, err error) {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return "", err
	}
	defer tx.Rollback(ctx)

	var expiresAt time.Time
	var consumed *time.Time
	err = tx.QueryRow(ctx, `
		SELECT user_id::text, expires_at, consumed_at FROM device_link_codes WHERE code = $1 FOR UPDATE
	`, code).Scan(&userID, &expiresAt, &consumed)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrNotFound
	}
	if err != nil {
		return "", err
	}
	if consumed != nil {
		return "", ErrConflict
	}
	if time.Now().UTC().After(expiresAt) {
		return "", ErrNotFound
	}
	_, err = tx.Exec(ctx, `
		UPDATE device_link_codes SET consumed_at = $2 WHERE code = $1
	`, code, time.Now().UTC())
	if err != nil {
		return "", err
	}
	if err := tx.Commit(ctx); err != nil {
		return "", err
	}
	return userID, nil
}
