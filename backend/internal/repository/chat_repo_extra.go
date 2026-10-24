package repository

import (
	"context"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
)

func (r *ChatRepo) StarMessage(ctx context.Context, userID, messageID string) error {
	tag, err := r.db.Exec(ctx, `
		INSERT INTO message_stars (user_id, message_id, created_at)
		SELECT $1, m.id, NOW()
		FROM messages m
		JOIN conversation_members cm ON cm.conversation_id = m.conversation_id
			AND cm.user_id = $1 AND cm.left_at IS NULL
		WHERE m.id = $2
		ON CONFLICT DO NOTHING
	`, userID, messageID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		ok, err := r.messageVisibleTo(ctx, userID, messageID)
		if err != nil {
			return err
		}
		if !ok {
			return ErrNotFound
		}
	}
	return nil
}

func (r *ChatRepo) UnstarMessage(ctx context.Context, userID, messageID string) error {
	_, err := r.db.Exec(ctx, `
		DELETE FROM message_stars WHERE user_id = $1 AND message_id = $2
	`, userID, messageID)
	return err
}

func (r *ChatRepo) ListStarred(ctx context.Context, userID string, limit int) ([]domain.Message, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	rows, err := r.db.Query(ctx, `
		SELECT `+messageSelectCols+`
		FROM message_stars s
		JOIN messages m ON m.id = s.message_id
		WHERE s.user_id = $1
		ORDER BY s.created_at DESC
		LIMIT $2
	`, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanMessages(rows)
}

func (r *ChatRepo) StarredIDs(ctx context.Context, userID string, messageIDs []string) (map[string]bool, error) {
	out := map[string]bool{}
	if len(messageIDs) == 0 {
		return out, nil
	}
	rows, err := r.db.Query(ctx, `
		SELECT message_id::text FROM message_stars
		WHERE user_id = $1 AND message_id = ANY($2::uuid[])
	`, userID, messageIDs)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out[id] = true
	}
	return out, rows.Err()
}

func (r *ChatRepo) ReactionsForMessages(ctx context.Context, messageIDs []string) (map[string][]domain.Reaction, error) {
	out := map[string][]domain.Reaction{}
	if len(messageIDs) == 0 {
		return out, nil
	}
	rows, err := r.db.Query(ctx, `
		SELECT message_id::text, user_id::text, emoji, created_at
		FROM message_reactions
		WHERE message_id = ANY($1::uuid[])
		ORDER BY created_at ASC
	`, messageIDs)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var rx domain.Reaction
		if err := rows.Scan(&rx.MessageID, &rx.UserID, &rx.Emoji, &rx.CreatedAt); err != nil {
			return nil, err
		}
		out[rx.MessageID] = append(out[rx.MessageID], rx)
	}
	return out, rows.Err()
}

type MemberPrefsPatch struct {
	MutedUntil     *time.Time
	ClearMute      bool
	Archived       *bool
	Pinned         *bool
	ClearedBefore  *int64
}

func (r *ChatRepo) PatchMemberPrefs(ctx context.Context, conversationID, userID string, p MemberPrefsPatch) error {
	if p.ClearMute {
		if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET muted_until = NULL WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID); err != nil {
			return err
		}
	} else if p.MutedUntil != nil {
		if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET muted_until = $3 WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID, *p.MutedUntil); err != nil {
			return err
		}
	}
	if p.Archived != nil {
		if *p.Archived {
			if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET archived_at = NOW() WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID); err != nil {
				return err
			}
		} else {
			if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET archived_at = NULL WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID); err != nil {
				return err
			}
		}
	}
	if p.Pinned != nil {
		if *p.Pinned {
			if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET pinned_at = NOW() WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID); err != nil {
				return err
			}
		} else {
			if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET pinned_at = NULL WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID); err != nil {
				return err
			}
		}
	}
	if p.ClearedBefore != nil {
		if _, err := r.db.Exec(ctx, `UPDATE conversation_members SET cleared_before_seq = GREATEST(cleared_before_seq, $3) WHERE conversation_id = $1 AND user_id = $2`, conversationID, userID, *p.ClearedBefore); err != nil {
			return err
		}
	}
	return nil
}

func (r *ChatRepo) TouchUserLastSeen(ctx context.Context, userID string) error {
	_, err := r.db.Exec(ctx, `UPDATE users SET last_seen_at = NOW() WHERE id = $1`, userID)
	return err
}

func (r *ChatRepo) UserLastSeen(ctx context.Context, userID string) (*time.Time, error) {
	var t *time.Time
	err := r.db.QueryRow(ctx, `SELECT last_seen_at FROM users WHERE id = $1`, userID).Scan(&t)
	return t, err
}

func (r *ChatRepo) messageVisibleTo(ctx context.Context, userID, messageID string) (bool, error) {
	var ok bool
	err := r.db.QueryRow(ctx, `
		SELECT EXISTS(
			SELECT 1 FROM messages m
			JOIN conversation_members cm ON cm.conversation_id = m.conversation_id
				AND cm.user_id = $1 AND cm.left_at IS NULL
			WHERE m.id = $2
		)
	`, userID, messageID).Scan(&ok)
	return ok, err
}

func (r *ChatRepo) CreateGroup(ctx context.Context, convID, creatorID, title string, memberIDs []string) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	now := time.Now().UTC()
	if _, err := tx.Exec(ctx, `
		INSERT INTO conversations (id, type, title, next_seq, created_by, created_at, updated_at, description)
		VALUES ($1, 'group', $2, 0, $3, $4, $4, '')
	`, convID, title, creatorID, now); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `
		INSERT INTO conversation_members (conversation_id, user_id, role, joined_at)
		VALUES ($1, $2, 'owner', $3)
	`, convID, creatorID, now); err != nil {
		return err
	}
	for _, mid := range memberIDs {
		if mid == creatorID {
			continue
		}
		if _, err := tx.Exec(ctx, `
			INSERT INTO conversation_members (conversation_id, user_id, role, joined_at)
			VALUES ($1, $2, 'member', $3)
			ON CONFLICT DO NOTHING
		`, convID, mid, now); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}

func (r *ChatRepo) AddMember(ctx context.Context, convID, userID, role string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_members (conversation_id, user_id, role, joined_at)
		VALUES ($1, $2, $3, NOW())
		ON CONFLICT (conversation_id, user_id) DO UPDATE
		SET left_at = NULL, role = EXCLUDED.role
	`, convID, userID, role)
	return err
}

func (r *ChatRepo) RemoveMember(ctx context.Context, convID, userID string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE conversation_members SET left_at = NOW()
		WHERE conversation_id = $1 AND user_id = $2
	`, convID, userID)
	return err
}

func (r *ChatRepo) MemberRole(ctx context.Context, convID, userID string) (string, error) {
	var role string
	err := r.db.QueryRow(ctx, `
		SELECT role FROM conversation_members
		WHERE conversation_id = $1 AND user_id = $2 AND left_at IS NULL
	`, convID, userID).Scan(&role)
	return role, err
}

func (r *ChatRepo) ConversationType(ctx context.Context, convID string) (string, error) {
	var typ string
	err := r.db.QueryRow(ctx, `SELECT type FROM conversations WHERE id = $1`, convID).Scan(&typ)
	return typ, err
}

func (r *ChatRepo) ListMembersWithRoles(ctx context.Context, conversationID string) ([]domain.GroupMember, error) {
	rows, err := r.db.Query(ctx, `
		SELECT user_id::text, role FROM conversation_members
		WHERE conversation_id = $1 AND left_at IS NULL
		ORDER BY
			CASE role WHEN 'owner' THEN 0 WHEN 'admin' THEN 1 ELSE 2 END,
			joined_at ASC
	`, conversationID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.GroupMember, 0)
	for rows.Next() {
		var m domain.GroupMember
		if err := rows.Scan(&m.UserID, &m.Role); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *ChatRepo) CountOwners(ctx context.Context, convID string) (int, error) {
	var n int
	err := r.db.QueryRow(ctx, `
		SELECT COUNT(*) FROM conversation_members
		WHERE conversation_id = $1 AND left_at IS NULL AND role = 'owner'
	`, convID).Scan(&n)
	return n, err
}

func (r *ChatRepo) SetMemberRole(ctx context.Context, convID, userID, role string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE conversation_members SET role = $3
		WHERE conversation_id = $1 AND user_id = $2 AND left_at IS NULL
	`, convID, userID, role)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *ChatRepo) TransferOwner(ctx context.Context, convID, fromOwner, toUser string) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	tag, err := tx.Exec(ctx, `
		UPDATE conversation_members SET role = 'admin'
		WHERE conversation_id = $1 AND user_id = $2 AND left_at IS NULL AND role = 'owner'
	`, convID, fromOwner)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	tag, err = tx.Exec(ctx, `
		UPDATE conversation_members SET role = 'owner'
		WHERE conversation_id = $1 AND user_id = $2 AND left_at IS NULL
	`, convID, toUser)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return tx.Commit(ctx)
}

type GroupSettingsPatch struct {
	Title                *string
	Description          *string
	JoinApprovalRequired *bool
}

func (r *ChatRepo) PatchGroupSettings(ctx context.Context, convID string, p GroupSettingsPatch) error {
	if p.Title != nil {
		if _, err := r.db.Exec(ctx, `
			UPDATE conversations SET title = $2, updated_at = NOW() WHERE id = $1 AND type = 'group'
		`, convID, *p.Title); err != nil {
			return err
		}
	}
	if p.Description != nil {
		if _, err := r.db.Exec(ctx, `
			UPDATE conversations SET description = $2, updated_at = NOW() WHERE id = $1 AND type = 'group'
		`, convID, *p.Description); err != nil {
			return err
		}
	}
	if p.JoinApprovalRequired != nil {
		if _, err := r.db.Exec(ctx, `
			UPDATE conversations SET join_approval_required = $2, updated_at = NOW()
			WHERE id = $1 AND type = 'group'
		`, convID, *p.JoinApprovalRequired); err != nil {
			return err
		}
	}
	return nil
}

func (r *ChatRepo) InsertConversationEvent(ctx context.Context, conversationID string, seq int64, kind string, payload []byte) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_events (id, conversation_id, seq, kind, payload, created_at)
		VALUES ($1, $2, $3, $4, $5::jsonb, NOW())
		ON CONFLICT (conversation_id, seq) DO NOTHING
	`, uuid.NewString(), conversationID, seq, kind, string(payload))
	return err
}

func (r *ChatRepo) MemberCount(ctx context.Context, convID string) (int, error) {
	var n int
	err := r.db.QueryRow(ctx, `
		SELECT COUNT(*) FROM conversation_members
		WHERE conversation_id = $1 AND left_at IS NULL
	`, convID).Scan(&n)
	return n, err
}
