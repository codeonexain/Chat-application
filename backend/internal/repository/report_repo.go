package repository

import (
	"context"
	"encoding/json"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

type AbuseReport struct {
	ID              string    `json:"id"`
	ReporterID      string    `json:"reporter_id"`
	TargetUserID    *string   `json:"target_user_id,omitempty"`
	TargetMessageID *string   `json:"target_message_id,omitempty"`
	Reason          string    `json:"reason"`
	Detail          string    `json:"detail,omitempty"`
	Status          string    `json:"status"`
	CreatedAt       time.Time `json:"created_at"`
}

type ReportRepo struct{ db *pgxpool.Pool }

func NewReportRepo(db *pgxpool.Pool) *ReportRepo { return &ReportRepo{db: db} }

func (r *ReportRepo) Create(ctx context.Context, reporterID string, targetUser, targetMsg *string, reason, detail string) (AbuseReport, error) {
	rep := AbuseReport{
		ID: uuid.NewString(), ReporterID: reporterID, TargetUserID: targetUser, TargetMessageID: targetMsg,
		Reason: reason, Detail: detail, Status: "open", CreatedAt: time.Now().UTC(),
	}
	_, err := r.db.Exec(ctx, `
		INSERT INTO abuse_reports (id, reporter_id, target_user_id, target_message_id, reason, detail, status, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, rep.ID, rep.ReporterID, rep.TargetUserID, rep.TargetMessageID, rep.Reason, rep.Detail, rep.Status, rep.CreatedAt)
	return rep, err
}

func (r *ReportRepo) LogPush(ctx context.Context, userID, deviceID, provider, messageID, status, detail string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO push_delivery_log (id, user_id, device_id, provider, message_id, status, detail, created_at)
		VALUES ($1,$2,NULLIF($3,'')::uuid,$4,NULLIF($5,'')::uuid,$6,$7,NOW())
	`, uuid.NewString(), userID, deviceID, provider, messageID, status, detail)
	return err
}

type ErasureJob struct {
	ID        string
	UserID    string
	Status    string
	RunAfter  time.Time
	CreatedAt time.Time
}

func (r *ErasureRepo) DueJobs(ctx context.Context, limit int) ([]ErasureJob, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id::text, user_id::text, status, run_after, created_at
		FROM account_erasure_jobs
		WHERE status = 'scheduled' AND run_after <= NOW()
		ORDER BY run_after ASC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]ErasureJob, 0)
	for rows.Next() {
		var j ErasureJob
		if err := rows.Scan(&j.ID, &j.UserID, &j.Status, &j.RunAfter, &j.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, j)
	}
	return out, rows.Err()
}

func (r *ErasureRepo) Mark(ctx context.Context, id, status string) error {
	_, err := r.db.Exec(ctx, `UPDATE account_erasure_jobs SET status = $2 WHERE id = $1`, id, status)
	return err
}

func (r *ErasureRepo) DeleteUserCascade(ctx context.Context, userID string) error {
	_, err := r.db.Exec(ctx, `DELETE FROM users WHERE id = $1`, userID)
	return err
}

func (r *ReportRepo) ExportAccount(ctx context.Context, userID string) ([]byte, error) {
	type export struct {
		UserID        string          `json:"user_id"`
		Conversations json.RawMessage `json:"conversations"`
		Messages      json.RawMessage `json:"messages"`
		ExportedAt    time.Time       `json:"exported_at"`
	}
	var convs, msgs []byte
	_ = r.db.QueryRow(ctx, `
		SELECT COALESCE(json_agg(row_to_json(t)), '[]'::json)
		FROM (
			SELECT c.id, c.type, c.title, c.created_at
			FROM conversations c
			JOIN conversation_members cm ON cm.conversation_id = c.id
			WHERE cm.user_id = $1
		) t
	`, userID).Scan(&convs)
	_ = r.db.QueryRow(ctx, `
		SELECT COALESCE(json_agg(row_to_json(t)), '[]'::json)
		FROM (
			SELECT m.id, m.conversation_id, m.sender_id, m.seq, m.body, encode(m.envelope, 'base64') AS envelope, m.created_at
			FROM messages m
			JOIN conversation_members cm ON cm.conversation_id = m.conversation_id
			WHERE cm.user_id = $1
			ORDER BY m.created_at DESC
			LIMIT 5000
		) t
	`, userID).Scan(&msgs)
	return json.Marshal(export{
		UserID: userID, Conversations: convs, Messages: msgs, ExportedAt: time.Now().UTC(),
	})
}
