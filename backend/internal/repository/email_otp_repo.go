package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type EmailOTP struct {
	ID         string
	Email      string
	Purpose    string
	CodeHash   string
	Attempts   int
	ExpiresAt  time.Time
	ConsumedAt *time.Time
	CreatedAt  time.Time
}

type EmailOTPRepo struct {
	db *pgxpool.Pool
}

func NewEmailOTPRepo(db *pgxpool.Pool) *EmailOTPRepo {
	return &EmailOTPRepo{db: db}
}

func (r *EmailOTPRepo) InvalidateOpen(ctx context.Context, email, purpose string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE email_otps SET consumed_at = now()
		WHERE email = $1 AND purpose = $2 AND consumed_at IS NULL
	`, email, purpose)
	return err
}

func (r *EmailOTPRepo) Create(ctx context.Context, row EmailOTP) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO email_otps (id, email, purpose, code_hash, attempts, expires_at, created_at)
		VALUES ($1,$2,$3,$4,0,$5,$6)
	`, row.ID, row.Email, row.Purpose, row.CodeHash, row.ExpiresAt, row.CreatedAt)
	return err
}

func (r *EmailOTPRepo) LatestOpen(ctx context.Context, email, purpose string) (EmailOTP, error) {
	var o EmailOTP
	err := r.db.QueryRow(ctx, `
		SELECT id, email, purpose, code_hash, attempts, expires_at, consumed_at, created_at
		FROM email_otps
		WHERE email = $1 AND purpose = $2 AND consumed_at IS NULL
		ORDER BY created_at DESC
		LIMIT 1
	`, email, purpose).Scan(
		&o.ID, &o.Email, &o.Purpose, &o.CodeHash, &o.Attempts, &o.ExpiresAt, &o.ConsumedAt, &o.CreatedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return EmailOTP{}, ErrNotFound
	}
	return o, err
}

func (r *EmailOTPRepo) BumpAttempts(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `UPDATE email_otps SET attempts = attempts + 1 WHERE id = $1`, id)
	return err
}

func (r *EmailOTPRepo) Consume(ctx context.Context, id string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE email_otps SET consumed_at = now() WHERE id = $1 AND consumed_at IS NULL
	`, id)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}
