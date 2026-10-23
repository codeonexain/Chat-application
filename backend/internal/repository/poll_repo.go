package repository

import (
	"context"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

type PollOption struct {
	ID       string `json:"id"`
	Label    string `json:"label"`
	Position int    `json:"position"`
	Votes    int64  `json:"votes"`
}

type PollRepo struct{ db *pgxpool.Pool }

func NewPollRepo(db *pgxpool.Pool) *PollRepo { return &PollRepo{db: db} }

func (r *PollRepo) Create(ctx context.Context, messageID, question string, multi bool, options []string) ([]PollOption, error) {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(ctx)
	if _, err := tx.Exec(ctx, `
		INSERT INTO polls (message_id, question, multi, created_at) VALUES ($1,$2,$3,$4)
	`, messageID, question, multi, time.Now().UTC()); err != nil {
		return nil, err
	}
	out := make([]PollOption, 0, len(options))
	for i, label := range options {
		id := uuid.NewString()
		if _, err := tx.Exec(ctx, `
			INSERT INTO poll_options (id, message_id, label, position) VALUES ($1,$2,$3,$4)
		`, id, messageID, label, i); err != nil {
			return nil, err
		}
		out = append(out, PollOption{ID: id, Label: label, Position: i})
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return out, nil
}

func (r *PollRepo) Vote(ctx context.Context, optionID, userID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO poll_votes (option_id, user_id, created_at)
		VALUES ($1,$2,NOW())
		ON CONFLICT DO NOTHING
	`, optionID, userID)
	return err
}

func (r *PollRepo) OptionsForMessage(ctx context.Context, messageID string) ([]PollOption, error) {
	rows, err := r.db.Query(ctx, `
		SELECT o.id::text, o.label, o.position,
			(SELECT COUNT(*) FROM poll_votes v WHERE v.option_id = o.id)
		FROM poll_options o
		WHERE o.message_id = $1
		ORDER BY o.position ASC
	`, messageID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]PollOption, 0)
	for rows.Next() {
		var o PollOption
		if err := rows.Scan(&o.ID, &o.Label, &o.Position, &o.Votes); err != nil {
			return nil, err
		}
		out = append(out, o)
	}
	return out, rows.Err()
}
