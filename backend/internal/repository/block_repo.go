package repository

import (
	"context"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type BlockRepo struct {
	db *pgxpool.Pool
}

func NewBlockRepo(db *pgxpool.Pool) *BlockRepo {
	return &BlockRepo{db: db}
}

func (r *BlockRepo) Add(ctx context.Context, blockerID, blockedID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO blocks (blocker_id, blocked_id, created_at)
		VALUES ($1,$2,$3)
		ON CONFLICT DO NOTHING
	`, blockerID, blockedID, time.Now().UTC())
	return err
}

func (r *BlockRepo) Remove(ctx context.Context, blockerID, blockedID string) error {
	tag, err := r.db.Exec(ctx, `
		DELETE FROM blocks WHERE blocker_id = $1 AND blocked_id = $2
	`, blockerID, blockedID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *BlockRepo) List(ctx context.Context, blockerID string) ([]domain.Block, error) {
	rows, err := r.db.Query(ctx, `
		SELECT blocker_id, blocked_id, created_at
		FROM blocks WHERE blocker_id = $1
		ORDER BY created_at DESC
		LIMIT 200
	`, blockerID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Block, 0)
	for rows.Next() {
		var b domain.Block
		if err := rows.Scan(&b.BlockerID, &b.BlockedID, &b.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, b)
	}
	return out, rows.Err()
}

type ErasureRepo struct {
	db *pgxpool.Pool
}

func NewErasureRepo(db *pgxpool.Pool) *ErasureRepo {
	return &ErasureRepo{db: db}
}

func (r *ErasureRepo) Schedule(ctx context.Context, userID string, runAfter time.Time) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO account_erasure_jobs (id, user_id, status, run_after, created_at)
		VALUES ($1,$2,'scheduled',$3,$4)
	`, uuid.NewString(), userID, runAfter, time.Now().UTC())
	return err
}
