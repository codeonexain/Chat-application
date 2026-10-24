package repository

import (
	"context"
	"encoding/json"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

const MaxPushAttempts = 5

type PushJob struct {
	ID          string
	UserID      string
	DeviceID    *string
	Provider    string
	Payload     json.RawMessage
	Attempts    int
	Status      string
	LastError   string
	AvailableAt time.Time
	CreatedAt   time.Time
	UpdatedAt   time.Time
}

type PushJobRepo struct{ db *pgxpool.Pool }

func NewPushJobRepo(db *pgxpool.Pool) *PushJobRepo { return &PushJobRepo{db: db} }

func (r *PushJobRepo) Enqueue(ctx context.Context, userID string, deviceID *string, provider string, payload any, delay time.Duration, attempts int, lastErr string) error {
	raw, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	now := time.Now().UTC()
	_, err = r.db.Exec(ctx, `
		INSERT INTO push_jobs (id, user_id, device_id, provider, payload, attempts, status, last_error, available_at, created_at, updated_at)
		VALUES ($1,$2,$3,$4,$5,$6,'pending',$7,$8,$9,$9)
	`, uuid.NewString(), userID, deviceID, provider, raw, attempts, lastErr, now.Add(delay), now)
	return err
}

func (r *PushJobRepo) ListDue(ctx context.Context, limit int) ([]PushJob, error) {
	if limit <= 0 {
		limit = 50
	}
	rows, err := r.db.Query(ctx, `
		SELECT id::text, user_id::text, COALESCE(device_id::text, ''), provider, payload, attempts, status, last_error, available_at, created_at, updated_at
		FROM push_jobs
		WHERE status = 'pending' AND available_at <= NOW()
		ORDER BY available_at ASC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]PushJob, 0)
	for rows.Next() {
		var j PushJob
		var deviceID string
		if err := rows.Scan(&j.ID, &j.UserID, &deviceID, &j.Provider, &j.Payload, &j.Attempts, &j.Status, &j.LastError, &j.AvailableAt, &j.CreatedAt, &j.UpdatedAt); err != nil {
			return nil, err
		}
		if deviceID != "" {
			j.DeviceID = &deviceID
		}
		out = append(out, j)
	}
	return out, rows.Err()
}

func (r *PushJobRepo) MarkSent(ctx context.Context, id string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE push_jobs SET status = 'sent', updated_at = NOW() WHERE id = $1
	`, id)
	return err
}

func (r *PushJobRepo) MarkRetryOrDLQ(ctx context.Context, id string, attempts int, lastErr string, delay time.Duration) error {
	status := "pending"
	if attempts >= MaxPushAttempts {
		status = "dlq"
	}
	_, err := r.db.Exec(ctx, `
		UPDATE push_jobs SET
			attempts = $2,
			status = $3,
			last_error = $4,
			available_at = $5,
			updated_at = NOW()
		WHERE id = $1
	`, id, attempts, status, lastErr, time.Now().UTC().Add(delay))
	return err
}

func (r *PushJobRepo) DeleteStaleTokens(ctx context.Context, olderThan time.Duration) (int64, error) {
	tag, err := r.db.Exec(ctx, `
		DELETE FROM push_tokens WHERE updated_at < $1
	`, time.Now().UTC().Add(-olderThan))
	if err != nil {
		return 0, err
	}
	return tag.RowsAffected(), nil
}
