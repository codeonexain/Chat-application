package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type RefreshRepo struct {
	db *pgxpool.Pool
}

func NewRefreshRepo(db *pgxpool.Pool) *RefreshRepo {
	return &RefreshRepo{db: db}
}

func (r *RefreshRepo) Create(ctx context.Context, t domain.RefreshToken) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO refresh_tokens (id, user_id, device_id, family_id, token_hash, expires_at, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7)
	`, t.ID, t.UserID, t.DeviceID, t.FamilyID, t.TokenHash, t.ExpiresAt, t.CreatedAt)
	return err
}

func (r *RefreshRepo) ByHash(ctx context.Context, hash string) (domain.RefreshToken, error) {
	var t domain.RefreshToken
	err := r.db.QueryRow(ctx, `
		SELECT id, user_id, device_id, family_id, token_hash, expires_at, revoked_at, replaced_by, created_at
		FROM refresh_tokens WHERE token_hash = $1
	`, hash).Scan(&t.ID, &t.UserID, &t.DeviceID, &t.FamilyID, &t.TokenHash, &t.ExpiresAt, &t.RevokedAt, &t.ReplacedBy, &t.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.RefreshToken{}, ErrNotFound
	}
	return t, err
}

func (r *RefreshRepo) MarkReplaced(ctx context.Context, id, replacedBy string) error {
	now := time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE refresh_tokens SET revoked_at = $2, replaced_by = $3 WHERE id = $1
	`, id, now, replacedBy)
	return err
}

func (r *RefreshRepo) RevokeFamily(ctx context.Context, familyID string) error {
	now := time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE refresh_tokens SET revoked_at = $2
		WHERE family_id = $1 AND revoked_at IS NULL
	`, familyID, now)
	return err
}

func (r *RefreshRepo) RevokeDevice(ctx context.Context, deviceID string) error {
	now := time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE refresh_tokens SET revoked_at = $2
		WHERE device_id = $1 AND revoked_at IS NULL
	`, deviceID, now)
	return err
}

func (r *RefreshRepo) RevokeUser(ctx context.Context, userID string) error {
	now := time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE refresh_tokens SET revoked_at = $2
		WHERE user_id = $1 AND revoked_at IS NULL
	`, userID, now)
	return err
}
