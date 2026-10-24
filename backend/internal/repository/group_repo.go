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
	ID               string     `json:"id"`
	ConversationID   string     `json:"conversation_id"`
	Token            string     `json:"token,omitempty"`
	ExpiresAt        *time.Time `json:"expires_at,omitempty"`
	MaxUses          *int       `json:"max_uses,omitempty"`
	UseCount         int        `json:"use_count"`
	RequiresApproval bool       `json:"requires_approval"`
	CreatedAt        time.Time  `json:"created_at"`
	RevokedAt        *time.Time `json:"revoked_at,omitempty"`
}

type InviteCreateOpts struct {
	ExpiresAt        *time.Time
	MaxUses          *int
	RequiresApproval bool
}

type GroupRepo struct{ db *pgxpool.Pool }

func NewGroupRepo(db *pgxpool.Pool) *GroupRepo { return &GroupRepo{db: db} }

func hashToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

func (r *GroupRepo) CreateInvite(ctx context.Context, conversationID, createdBy string, opts InviteCreateOpts) (GroupInvite, error) {
	token := uuid.NewString() + uuid.NewString()
	inv := GroupInvite{
		ID:               uuid.NewString(),
		ConversationID:   conversationID,
		Token:            token,
		ExpiresAt:        opts.ExpiresAt,
		MaxUses:          opts.MaxUses,
		RequiresApproval: opts.RequiresApproval,
		CreatedAt:        time.Now().UTC(),
	}
	_, err := r.db.Exec(ctx, `
		INSERT INTO group_invite_links (
			id, conversation_id, token_hash, created_by, expires_at, max_uses,
			use_count, requires_approval, created_at
		) VALUES ($1,$2,$3,$4,$5,$6,0,$7,$8)
	`, inv.ID, conversationID, hashToken(token), createdBy, opts.ExpiresAt, opts.MaxUses,
		opts.RequiresApproval, inv.CreatedAt)
	return inv, err
}

func (r *GroupRepo) RevokeInvite(ctx context.Context, conversationID, inviteID string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE group_invite_links SET revoked_at = NOW()
		WHERE id = $1 AND conversation_id = $2 AND revoked_at IS NULL
	`, inviteID, conversationID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *GroupRepo) ListInvites(ctx context.Context, conversationID string) ([]GroupInvite, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id::text, conversation_id::text, expires_at, max_uses, use_count,
			COALESCE(requires_approval, false), created_at, revoked_at
		FROM group_invite_links
		WHERE conversation_id = $1
		ORDER BY created_at DESC
		LIMIT 50
	`, conversationID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]GroupInvite, 0)
	for rows.Next() {
		var inv GroupInvite
		if err := rows.Scan(&inv.ID, &inv.ConversationID, &inv.ExpiresAt, &inv.MaxUses,
			&inv.UseCount, &inv.RequiresApproval, &inv.CreatedAt, &inv.RevokedAt); err != nil {
			return nil, err
		}
		out = append(out, inv)
	}
	return out, rows.Err()
}

// RedeemInvite returns conversationID, pendingApproval, error.
func (r *GroupRepo) RedeemInvite(ctx context.Context, token, userID string) (string, bool, error) {
	var convID string
	var joinApproval bool
	var linkRequiresApproval bool
	var maxUses *int
	var useCount int
	var expiresAt *time.Time
	var revokedAt *time.Time
	err := r.db.QueryRow(ctx, `
		SELECT l.conversation_id::text, c.join_approval_required, COALESCE(l.requires_approval, false),
			l.max_uses, l.use_count, l.expires_at, l.revoked_at
		FROM group_invite_links l
		JOIN conversations c ON c.id = l.conversation_id
		WHERE l.token_hash = $1
	`, hashToken(token)).Scan(&convID, &joinApproval, &linkRequiresApproval, &maxUses, &useCount, &expiresAt, &revokedAt)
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
	needsApproval := joinApproval || linkRequiresApproval
	if needsApproval {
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
