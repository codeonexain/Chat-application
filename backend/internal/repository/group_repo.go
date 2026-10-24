package repository

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type GroupInvite struct {
	ID             string     `json:"id"`
	ConversationID string     `json:"conversation_id"`
	Token          string     `json:"token,omitempty"`
	ExpiresAt      *time.Time `json:"expires_at,omitempty"`
	MaxUses        *int       `json:"max_uses,omitempty"`
	UseCount       int        `json:"use_count"`
	CreatedAt      time.Time  `json:"created_at"`
}

type GroupRepo struct{ db *pgxpool.Pool }

func NewGroupRepo(db *pgxpool.Pool) *GroupRepo { return &GroupRepo{db: db} }

func hashToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

func (r *GroupRepo) CreateInvite(ctx context.Context, conversationID, createdBy string, expiresAt *time.Time, maxUses *int) (GroupInvite, error) {
	token := uuid.NewString() + uuid.NewString()
	inv := GroupInvite{
		ID: uuid.NewString(), ConversationID: conversationID, Token: token,
		ExpiresAt: expiresAt, MaxUses: maxUses, CreatedAt: time.Now().UTC(),
	}
	_, err := r.db.Exec(ctx, `
		INSERT INTO group_invite_links (id, conversation_id, token_hash, created_by, expires_at, max_uses, use_count, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,0,$7)
	`, inv.ID, conversationID, hashToken(token), createdBy, expiresAt, maxUses, inv.CreatedAt)
	return inv, err
}

func (r *GroupRepo) RedeemInvite(ctx context.Context, token, userID string) (string, bool, error) {
	var convID string
	var joinApproval bool
	var maxUses *int
	var useCount int
	var expiresAt *time.Time
	var revokedAt *time.Time
	err := r.db.QueryRow(ctx, `
		SELECT l.conversation_id::text, c.join_approval_required, l.max_uses, l.use_count, l.expires_at, l.revoked_at
		FROM group_invite_links l
		JOIN conversations c ON c.id = l.conversation_id
		WHERE l.token_hash = $1
	`, hashToken(token)).Scan(&convID, &joinApproval, &maxUses, &useCount, &expiresAt, &revokedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", false, ErrNotFound
	}
	if err != nil {
		return "", false, err
	}
	if revokedAt != nil || (expiresAt != nil && expiresAt.Before(time.Now().UTC())) {
		return "", false, ErrNotFound
	}
	if maxUses != nil && useCount >= *maxUses {
		return "", false, ErrNotFound
	}
	if joinApproval {
		_, err = r.db.Exec(ctx, `
			INSERT INTO group_join_requests (conversation_id, user_id, status, created_at)
			VALUES ($1,$2,'pending',NOW())
			ON CONFLICT (conversation_id, user_id) DO UPDATE SET status = 'pending', created_at = NOW()
		`, convID, userID)
		return convID, true, err
	}
	_, err = r.db.Exec(ctx, `
		UPDATE group_invite_links SET use_count = use_count + 1 WHERE token_hash = $1
	`, hashToken(token))
	if err != nil {
		return "", false, err
	}
	return convID, false, nil
}

func (r *GroupRepo) ListJoinRequests(ctx context.Context, conversationID string) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		SELECT user_id::text FROM group_join_requests
		WHERE conversation_id = $1 AND status = 'pending'
		ORDER BY created_at ASC
	`, conversationID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

func (r *GroupRepo) SetJoinRequest(ctx context.Context, conversationID, userID, status string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE group_join_requests SET status = $3
		WHERE conversation_id = $1 AND user_id = $2 AND status = 'pending'
	`, conversationID, userID, status)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *GroupRepo) SetDescription(ctx context.Context, conversationID, description string) error {
	_, err := r.db.Exec(ctx, `UPDATE conversations SET description = $2 WHERE id = $1`, conversationID, description)
	return err
}
