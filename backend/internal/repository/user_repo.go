package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type UserRepo struct {
	db *pgxpool.Pool
}

func NewUserRepo(db *pgxpool.Pool) *UserRepo {
	return &UserRepo{db: db}
}

func (r *UserRepo) Create(ctx context.Context, u domain.User) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO users (id, email, display_name, password_hash, bio, status, locale, timezone, created_at, email_hash)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, encode(sha256(convert_to(lower($2), 'UTF8')), 'hex'))
	`, u.ID, u.Email, u.DisplayName, u.PasswordHash, u.Bio, u.Status, u.Locale, u.Timezone, u.CreatedAt)
	return err
}

func (r *UserRepo) ByEmailHashes(ctx context.Context, hashes []string, excludeUserID string) ([]domain.ContactMatch, error) {
	if len(hashes) == 0 {
		return []domain.ContactMatch{}, nil
	}
	rows, err := r.db.Query(ctx, `
		SELECT id, email, display_name, email_hash
		FROM users
		WHERE email_hash = ANY($1)
		  AND id <> $2
		  AND status = 'active'
		LIMIT 100
	`, hashes, excludeUserID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ContactMatch, 0)
	for rows.Next() {
		var m domain.ContactMatch
		if err := rows.Scan(&m.UserID, &m.Email, &m.DisplayName, &m.EmailHash); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *UserRepo) ByEmail(ctx context.Context, email string) (domain.User, error) {
	return r.scanOne(ctx, `
		SELECT id, email, display_name, password_hash, bio, status, locale, timezone, created_at,
			email_verified_at, deleted_at, deletion_grace_until
		FROM users WHERE email = $1
	`, email)
}

func (r *UserRepo) ByID(ctx context.Context, id string) (domain.User, error) {
	return r.scanOne(ctx, `
		SELECT id, email, display_name, password_hash, bio, status, locale, timezone, created_at,
			email_verified_at, deleted_at, deletion_grace_until
		FROM users WHERE id = $1
	`, id)
}

func (r *UserRepo) MarkEmailVerified(ctx context.Context, userID string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE users SET email_verified_at = COALESCE(email_verified_at, now()) WHERE id = $1
	`, userID)
	return err
}

func (r *UserRepo) UpdateDisplayName(ctx context.Context, userID, name string) error {
	_, err := r.db.Exec(ctx, `UPDATE users SET display_name = $2 WHERE id = $1`, userID, name)
	return err
}

func (r *UserRepo) UpdatePasswordHash(ctx context.Context, userID, hash string) error {
	_, err := r.db.Exec(ctx, `UPDATE users SET password_hash = $2 WHERE id = $1`, userID, hash)
	return err
}

func (r *UserRepo) ScheduleDeletion(ctx context.Context, userID string, graceUntil time.Time) error {
	now := time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE users
		SET status = 'pending_deletion', deleted_at = $2, deletion_grace_until = $3
		WHERE id = $1
	`, userID, now, graceUntil)
	return err
}

func (r *UserRepo) scanOne(ctx context.Context, q string, arg any) (domain.User, error) {
	var u domain.User
	var status string
	err := r.db.QueryRow(ctx, q, arg).Scan(
		&u.ID, &u.Email, &u.DisplayName, &u.PasswordHash, &u.Bio, &status,
		&u.Locale, &u.Timezone, &u.CreatedAt, &u.EmailVerifiedAt, &u.DeletedAt, &u.DeletionGraceUntil,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.User{}, err
	}
	u.Status = domain.UserStatus(status)
	return u, err
}
