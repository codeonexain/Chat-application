package repository

import (
	"context"
	"errors"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type StatusCallRepo struct{ db *pgxpool.Pool }

func NewStatusCallRepo(db *pgxpool.Pool) *StatusCallRepo { return &StatusCallRepo{db: db} }

func (r *StatusCallRepo) CreateStatus(ctx context.Context, p domain.StatusPost) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO status_posts (id, user_id, body, media_id, music_title, mentioned_conversation_id, created_at, expires_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, p.ID, p.UserID, p.Body, p.MediaID, p.MusicTitle, p.MentionedConversationID, p.CreatedAt, p.ExpiresAt)
	return err
}

func (r *StatusCallRepo) ListActive(ctx context.Context, viewerID string) ([]domain.StatusPost, error) {
	rows, err := r.db.Query(ctx, `
		SELECT s.id, s.user_id, s.body, s.media_id, COALESCE(s.music_title, ''), s.mentioned_conversation_id,
			s.created_at, s.expires_at,
			(SELECT COUNT(*) FROM status_views v WHERE v.status_id = s.id)
		FROM status_posts s
		WHERE s.expires_at > NOW()
		  AND (
			s.user_id = $1
			OR EXISTS (
				SELECT 1 FROM contacts c WHERE c.user_id = $1 AND c.contact_user_id = s.user_id
			)
			OR EXISTS (
				SELECT 1 FROM direct_pairs dp
				WHERE (dp.user_a = $1 AND dp.user_b = s.user_id)
				   OR (dp.user_b = $1 AND dp.user_a = s.user_id)
			)
		  )
		ORDER BY s.created_at DESC
		LIMIT 100
	`, viewerID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.StatusPost, 0)
	for rows.Next() {
		var p domain.StatusPost
		if err := rows.Scan(&p.ID, &p.UserID, &p.Body, &p.MediaID, &p.MusicTitle, &p.MentionedConversationID,
			&p.CreatedAt, &p.ExpiresAt, &p.ViewCount); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (r *StatusCallRepo) ViewStatus(ctx context.Context, statusID, viewerID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO status_views (status_id, viewer_id, viewed_at)
		VALUES ($1,$2,NOW()) ON CONFLICT DO NOTHING
	`, statusID, viewerID)
	return err
}

func (r *StatusCallRepo) CreateCall(ctx context.Context, c domain.CallSession) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO call_sessions (id, conversation_id, caller_id, callee_id, kind, status, sdp_offer, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, c.ID, c.ConversationID, c.CallerID, c.CalleeID, c.Kind, c.Status, c.SDPOffer, c.CreatedAt)
	return err
}

func (r *StatusCallRepo) UpdateCall(ctx context.Context, id, status string, answer *string) (domain.CallSession, error) {
	var c domain.CallSession
	err := r.db.QueryRow(ctx, `
		UPDATE call_sessions SET
			status = $2,
			sdp_answer = COALESCE($3, sdp_answer),
			ended_at = CASE WHEN $2 IN ('ended','rejected','missed') THEN NOW() ELSE ended_at END
		WHERE id = $1
		RETURNING id, conversation_id, caller_id, callee_id, kind, status, sdp_offer, sdp_answer, created_at, ended_at
	`, id, status, answer).Scan(
		&c.ID, &c.ConversationID, &c.CallerID, &c.CalleeID, &c.Kind, &c.Status,
		&c.SDPOffer, &c.SDPAnswer, &c.CreatedAt, &c.EndedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.CallSession{}, ErrNotFound
	}
	return c, err
}

func (r *StatusCallRepo) ByCallID(ctx context.Context, id string) (domain.CallSession, error) {
	var c domain.CallSession
	err := r.db.QueryRow(ctx, `
		SELECT id, conversation_id, caller_id, callee_id, kind, status, sdp_offer, sdp_answer, created_at, ended_at
		FROM call_sessions WHERE id = $1
	`, id).Scan(
		&c.ID, &c.ConversationID, &c.CallerID, &c.CalleeID, &c.Kind, &c.Status,
		&c.SDPOffer, &c.SDPAnswer, &c.CreatedAt, &c.EndedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.CallSession{}, ErrNotFound
	}
	return c, err
}

func (r *StatusCallRepo) SetDisappearing(ctx context.Context, conversationID string, seconds int) error {
	_, err := r.db.Exec(ctx, `UPDATE conversations SET disappearing_seconds = $2 WHERE id = $1`, conversationID, seconds)
	return err
}

func (r *StatusCallRepo) ListCallsForUser(ctx context.Context, userID string, limit int) ([]domain.CallSession, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	rows, err := r.db.Query(ctx, `
		SELECT id, conversation_id, caller_id, callee_id, kind, status, sdp_offer, sdp_answer, created_at, ended_at
		FROM call_sessions
		WHERE caller_id = $1 OR callee_id = $1
		ORDER BY created_at DESC
		LIMIT $2
	`, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.CallSession, 0)
	for rows.Next() {
		var c domain.CallSession
		if err := rows.Scan(
			&c.ID, &c.ConversationID, &c.CallerID, &c.CalleeID, &c.Kind, &c.Status,
			&c.SDPOffer, &c.SDPAnswer, &c.CreatedAt, &c.EndedAt,
		); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}
