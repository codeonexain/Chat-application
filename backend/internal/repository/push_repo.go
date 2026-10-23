package repository

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

type PushRepo struct{ db *pgxpool.Pool }

func NewPushRepo(db *pgxpool.Pool) *PushRepo { return &PushRepo{db: db} }

func (r *PushRepo) Upsert(ctx context.Context, deviceID, provider, token string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO push_tokens (device_id, provider, token, updated_at)
		VALUES ($1,$2,$3,$4)
		ON CONFLICT (device_id) DO UPDATE
		SET provider = EXCLUDED.provider, token = EXCLUDED.token, updated_at = EXCLUDED.updated_at
	`, deviceID, provider, token, time.Now().UTC())
	return err
}

func (r *PushRepo) Delete(ctx context.Context, deviceID string) error {
	_, err := r.db.Exec(ctx, `DELETE FROM push_tokens WHERE device_id = $1`, deviceID)
	return err
}

func (r *PushRepo) TokensForUsers(ctx context.Context, userIDs []string) ([]struct {
	UserID, Provider, Token string
}, error) {
	rows, err := r.db.Query(ctx, `
		SELECT d.user_id::text, p.provider, p.token
		FROM push_tokens p
		JOIN devices d ON d.id = p.device_id
		WHERE d.user_id = ANY($1::uuid[]) AND d.status = 'active'
	`, userIDs)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]struct {
		UserID, Provider, Token string
	}, 0)
	for rows.Next() {
		var row struct {
			UserID, Provider, Token string
		}
		if err := rows.Scan(&row.UserID, &row.Provider, &row.Token); err != nil {
			return nil, err
		}
		out = append(out, row)
	}
	return out, rows.Err()
}
