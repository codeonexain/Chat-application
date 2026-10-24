package repository

import (
	"context"
	"errors"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type ChatRepo struct {
	db *pgxpool.Pool
}

func NewChatRepo(db *pgxpool.Pool) *ChatRepo {
	return &ChatRepo{db: db}
}

func (r *ChatRepo) FindDirect(ctx context.Context, userA, userB string) (string, error) {
	a, b := orderUsers(userA, userB)
	var id string
	err := r.db.QueryRow(ctx, `
		SELECT conversation_id FROM direct_pairs WHERE user_a = $1 AND user_b = $2
	`, a, b).Scan(&id)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrNotFound
	}
	return id, err
}

func (r *ChatRepo) CreateDirect(ctx context.Context, convID, creatorID, peerID string) error {
	a, b := orderUsers(creatorID, peerID)
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	now := time.Now().UTC()
	if _, err := tx.Exec(ctx, `
		INSERT INTO conversations (id, type, title, next_seq, created_by, created_at, updated_at)
		VALUES ($1, 'direct', '', 0, $2, $3, $3)
	`, convID, creatorID, now); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `
		INSERT INTO conversation_members (conversation_id, user_id, role, joined_at)
		VALUES ($1, $2, 'member', $4), ($1, $3, 'member', $4)
	`, convID, creatorID, peerID, now); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `
		INSERT INTO direct_pairs (user_a, user_b, conversation_id) VALUES ($1, $2, $3)
	`, a, b, convID); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (r *ChatRepo) IsMember(ctx context.Context, conversationID, userID string) (bool, error) {
	var ok bool
	err := r.db.QueryRow(ctx, `
		SELECT EXISTS(
			SELECT 1 FROM conversation_members
			WHERE conversation_id = $1 AND user_id = $2 AND left_at IS NULL
		)
	`, conversationID, userID).Scan(&ok)
	return ok, err
}

func (r *ChatRepo) MemberIDs(ctx context.Context, conversationID string) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		SELECT user_id FROM conversation_members
		WHERE conversation_id = $1 AND left_at IS NULL
	`, conversationID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]string, 0, 2)
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

// ListForUser returns inbox rows. archivedOnly=false → active (non-archived);
// archivedOnly=true → archived only.
func (r *ChatRepo) ListForUser(ctx context.Context, userID string, archivedOnly bool) ([]domain.Conversation, error) {
	rows, err := r.db.Query(ctx, `
		SELECT c.id, c.type, c.title, COALESCE(c.description, ''), c.created_at, c.updated_at,
			COALESCE(c.e2ee_required, false), COALESCE(c.join_approval_required, false),
			COALESCE(lm.body, ''),
			COALESCE(lm.message_type, 'text'),
			COALESCE(lm.sender_id::text, ''),
			COALESCE(lm.delivery_state, ''),
			COALESCE(lm.seq, 0),
			COALESCE((
				SELECT COUNT(*) FROM messages m
				LEFT JOIN message_hides h ON h.message_id = m.id AND h.user_id = $1
				WHERE m.conversation_id = c.id AND m.seq > cm.last_read_seq
				  AND m.seq > COALESCE(cm.cleared_before_seq, 0)
				  AND m.sender_id <> $1 AND h.message_id IS NULL
			), 0),
			COALESCE((
				SELECT u.id::text FROM conversation_members x
				JOIN users u ON u.id = x.user_id
				WHERE x.conversation_id = c.id AND x.user_id <> $1 AND x.left_at IS NULL
				LIMIT 1
			), ''),
			COALESCE((
				SELECT u.display_name FROM conversation_members x
				JOIN users u ON u.id = x.user_id
				WHERE x.conversation_id = c.id AND x.user_id <> $1 AND x.left_at IS NULL
				LIMIT 1
			), c.title),
			cm.muted_until, cm.archived_at, cm.pinned_at, cm.role
		FROM conversations c
		JOIN conversation_members cm ON cm.conversation_id = c.id AND cm.user_id = $1 AND cm.left_at IS NULL
		LEFT JOIN LATERAL (
			SELECT m.body, m.message_type, m.sender_id, m.seq,
				CASE WHEN m.sender_id = $1 THEN COALESCE((
					SELECT md.state::text FROM message_delivery md
					WHERE md.message_id = m.id
					ORDER BY CASE md.state WHEN 'read' THEN 3 WHEN 'delivered' THEN 2 ELSE 1 END DESC
					LIMIT 1
				), 'sent') ELSE '' END AS delivery_state
			FROM messages m
			LEFT JOIN message_hides h ON h.message_id = m.id AND h.user_id = $1
			WHERE m.conversation_id = c.id AND h.message_id IS NULL
			  AND m.seq > COALESCE(cm.cleared_before_seq, 0)
			ORDER BY m.seq DESC NULLS LAST
			LIMIT 1
		) lm ON true
		WHERE CASE WHEN $2 THEN cm.archived_at IS NOT NULL ELSE cm.archived_at IS NULL END
		ORDER BY cm.pinned_at DESC NULLS LAST, c.updated_at DESC
		LIMIT 100
	`, userID, archivedOnly)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Conversation, 0)
	for rows.Next() {
		var c domain.Conversation
		var typ string
		if err := rows.Scan(&c.ID, &typ, &c.Title, &c.Description, &c.CreatedAt, &c.UpdatedAt,
			&c.E2EERequired, &c.JoinApprovalRequired,
			&c.LastMessage, &c.LastMessageType, &c.LastSenderID, &c.LastDeliveryState,
			&c.LastSeq, &c.UnreadCount, &c.PeerUserID, &c.PeerName,
			&c.MutedUntil, &c.ArchivedAt, &c.PinnedAt, &c.MemberRole); err != nil {
			return nil, err
		}
		c.Type = domain.ConversationType(typ)
		if c.Title == "" {
			c.Title = c.PeerName
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (r *ChatRepo) MarkUnread(ctx context.Context, conversationID, userID string) error {
	// Drop read cursor one behind the latest visible peer-or-any message so unread ≥ 1 when possible.
	_, err := r.db.Exec(ctx, `
		UPDATE conversation_members cm
		SET last_read_seq = GREATEST(0, COALESCE((
			SELECT MAX(m.seq) - 1 FROM messages m
			LEFT JOIN message_hides h ON h.message_id = m.id AND h.user_id = cm.user_id
			WHERE m.conversation_id = cm.conversation_id AND h.message_id IS NULL
			  AND m.seq > COALESCE(cm.cleared_before_seq, 0)
		), 0))
		WHERE cm.conversation_id = $1 AND cm.user_id = $2 AND cm.left_at IS NULL
	`, conversationID, userID)
	return err
}

func (r *ChatRepo) SearchMessages(ctx context.Context, userID, query string, limit int) ([]domain.MessageSearchHit, error) {
	q := strings.TrimSpace(query)
	if q == "" {
		return nil, nil
	}
	if limit <= 0 || limit > 50 {
		limit = 30
	}
	rows, err := r.db.Query(ctx, `
		SELECT m.id::text, m.conversation_id::text,
			COALESCE(NULLIF(c.title, ''), (
				SELECT u.display_name FROM conversation_members x
				JOIN users u ON u.id = x.user_id
				WHERE x.conversation_id = c.id AND x.user_id <> $1 AND x.left_at IS NULL
				LIMIT 1
			), 'Chat'),
			m.sender_id::text, m.body, m.seq, m.created_at, COALESCE(m.message_type, 'text')
		FROM messages m
		JOIN conversation_members cm ON cm.conversation_id = m.conversation_id
			AND cm.user_id = $1 AND cm.left_at IS NULL
		JOIN conversations c ON c.id = m.conversation_id
		LEFT JOIN message_hides h ON h.message_id = m.id AND h.user_id = $1
		WHERE h.message_id IS NULL
		  AND m.seq > COALESCE(cm.cleared_before_seq, 0)
		  AND m.deleted_for_everyone_at IS NULL
		  AND m.body ILIKE $2
		  AND m.body <> ''
		ORDER BY m.created_at DESC
		LIMIT $3
	`, userID, "%"+q+"%", limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.MessageSearchHit, 0)
	for rows.Next() {
		var h domain.MessageSearchHit
		if err := rows.Scan(&h.MessageID, &h.ConversationID, &h.ConversationTitle,
			&h.SenderID, &h.Body, &h.Seq, &h.CreatedAt, &h.MessageType); err != nil {
			return nil, err
		}
		out = append(out, h)
	}
	return out, rows.Err()
}

func (r *ChatRepo) InsertMessage(ctx context.Context, m domain.Message) (domain.Message, error) {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return domain.Message{}, err
	}
	defer tx.Rollback(ctx)

	var seq int64
	if err := tx.QueryRow(ctx, `
		UPDATE conversations
		SET next_seq = next_seq + 1, updated_at = NOW()
		WHERE id = $1
		RETURNING next_seq
	`, m.ConversationID).Scan(&seq); err != nil {
		return domain.Message{}, err
	}
	m.Seq = seq
	if m.CreatedAt.IsZero() {
		m.CreatedAt = time.Now().UTC()
	}

	if m.MessageType == "" {
		m.MessageType = "text"
	}
	mentions := m.MentionedUserIDs
	if mentions == nil {
		mentions = []string{}
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO messages (
			id, conversation_id, sender_id, sender_device_id, client_message_id,
			seq, body, envelope, reply_to_id, forwarded_from_id, created_at, message_type, media_id,
			expires_at, view_once, mentioned_user_ids, link_preview_id
		) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17)
	`, m.ID, m.ConversationID, m.SenderID, m.SenderDeviceID, m.ClientMessageID,
		m.Seq, m.Body, m.Envelope, m.ReplyToID, m.ForwardedFromID, m.CreatedAt, m.MessageType, m.MediaID,
		m.ExpiresAt, m.ViewOnce, mentions, m.LinkPreviewID)
	if err != nil {
		return domain.Message{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.Message{}, err
	}
	return m, nil
}

const messageSelectCols = `
	m.id, m.conversation_id, m.sender_id, m.sender_device_id, m.client_message_id, m.seq, m.body,
	m.envelope, m.reply_to_id, m.forwarded_from_id, m.edited_at, m.deleted_for_everyone_at, m.created_at,
	COALESCE(m.message_type, 'text'), m.media_id, m.expires_at, COALESCE(m.view_once, false),
	COALESCE(m.mentioned_user_ids, '{}'::uuid[]), m.link_preview_id
`

func (r *ChatRepo) ByClientID(ctx context.Context, deviceID, clientMessageID string) (domain.Message, error) {
	return r.scanMessage(ctx, `
		SELECT `+messageSelectCols+`
		FROM messages m
		WHERE m.sender_device_id = $1 AND m.client_message_id = $2
	`, deviceID, clientMessageID)
}

func (r *ChatRepo) ByID(ctx context.Context, id string) (domain.Message, error) {
	return r.scanMessage(ctx, `
		SELECT `+messageSelectCols+`
		FROM messages m WHERE m.id = $1
	`, id)
}

func (r *ChatRepo) ListMessages(ctx context.Context, conversationID, userID string, afterSeq int64, limit int, query string) ([]domain.Message, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	q := `
		SELECT ` + messageSelectCols + `
		FROM messages m
		LEFT JOIN message_hides h ON h.message_id = m.id AND h.user_id = $4
		JOIN conversation_members cm ON cm.conversation_id = m.conversation_id AND cm.user_id = $4
		WHERE m.conversation_id = $1 AND m.seq > $2 AND h.message_id IS NULL
		  AND m.seq > COALESCE(cm.cleared_before_seq, 0)
	`
	args := []any{conversationID, afterSeq, limit, userID}
	if query != "" {
		q += ` AND m.body ILIKE $5 `
		args = append(args, "%"+query+"%")
	}
	q += ` ORDER BY m.seq ASC LIMIT $3 `
	rows, err := r.db.Query(ctx, q, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanMessages(rows)
}

func (r *ChatRepo) HideMessage(ctx context.Context, userID, messageID string) error {
	tag, err := r.db.Exec(ctx, `
		INSERT INTO message_hides (user_id, message_id, created_at)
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
		// Already hidden, or not a member / missing message.
		var exists bool
		err = r.db.QueryRow(ctx, `
			SELECT EXISTS(
				SELECT 1 FROM messages m
				JOIN conversation_members cm ON cm.conversation_id = m.conversation_id
					AND cm.user_id = $1 AND cm.left_at IS NULL
				WHERE m.id = $2
			)
		`, userID, messageID).Scan(&exists)
		if err != nil {
			return err
		}
		if !exists {
			return ErrNotFound
		}
	}
	return nil
}

// MaxDeliveryStates returns the strongest peer delivery state per message for the sender.
func (r *ChatRepo) MaxDeliveryStates(ctx context.Context, messageIDs []string, senderID string) (map[string]domain.DeliveryState, error) {
	out := make(map[string]domain.DeliveryState, len(messageIDs))
	if len(messageIDs) == 0 {
		return out, nil
	}
	rows, err := r.db.Query(ctx, `
		SELECT md.message_id::text,
			CASE
				WHEN bool_or(md.state = 'read') THEN 'read'
				WHEN bool_or(md.state = 'delivered') THEN 'delivered'
				ELSE 'sent'
			END
		FROM message_delivery md
		JOIN messages m ON m.id = md.message_id
		WHERE md.message_id = ANY($1::uuid[]) AND m.sender_id = $2
		GROUP BY md.message_id
	`, messageIDs, senderID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id, state string
		if err := rows.Scan(&id, &state); err != nil {
			return nil, err
		}
		out[id] = domain.DeliveryState(state)
	}
	return out, rows.Err()
}

func (r *ChatRepo) MarkDeliveriesRead(ctx context.Context, conversationID, readerID string, seq int64) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO message_delivery (message_id, recipient_user_id, state, updated_at)
		SELECT m.id, $2, 'read', NOW()
		FROM messages m
		WHERE m.conversation_id = $1 AND m.seq <= $3 AND m.sender_id <> $2
		ON CONFLICT (message_id, recipient_user_id) DO UPDATE
		SET state = 'read', updated_at = NOW()
	`, conversationID, readerID, seq)
	return err
}

func (r *ChatRepo) EditMessage(ctx context.Context, id, senderID, body string) (domain.Message, error) {
	now := time.Now().UTC()
	tag, err := r.db.Exec(ctx, `
		UPDATE messages SET body = $3, edited_at = $4
		WHERE id = $1 AND sender_id = $2 AND deleted_for_everyone_at IS NULL
	`, id, senderID, body, now)
	if err != nil {
		return domain.Message{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Message{}, ErrNotFound
	}
	return r.ByID(ctx, id)
}

func (r *ChatRepo) DeleteForEveryone(ctx context.Context, id, senderID string, window time.Duration) (domain.Message, error) {
	now := time.Now().UTC()
	tag, err := r.db.Exec(ctx, `
		UPDATE messages
		SET body = '', deleted_for_everyone_at = $3, deleted_body_placeholder = 'This message was deleted'
		WHERE id = $1 AND sender_id = $2
		  AND deleted_for_everyone_at IS NULL
		  AND created_at >= $4
	`, id, senderID, now, now.Add(-window))
	if err != nil {
		return domain.Message{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Message{}, ErrNotFound
	}
	return r.ByID(ctx, id)
}

func (r *ChatRepo) UpsertDelivery(ctx context.Context, messageID, recipientID string, state domain.DeliveryState) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO message_delivery (message_id, recipient_user_id, state, updated_at)
		VALUES ($1, $2, $3, NOW())
		ON CONFLICT (message_id, recipient_user_id) DO UPDATE
		SET state = CASE
			WHEN message_delivery.state = 'read' THEN 'read'
			WHEN message_delivery.state = 'delivered' AND EXCLUDED.state = 'sent' THEN 'delivered'
			ELSE EXCLUDED.state
		END,
		updated_at = NOW()
	`, messageID, recipientID, state)
	return err
}

func (r *ChatRepo) MarkRead(ctx context.Context, conversationID, userID string, seq int64) error {
	_, err := r.db.Exec(ctx, `
		UPDATE conversation_members
		SET last_read_seq = GREATEST(last_read_seq, $3)
		WHERE conversation_id = $1 AND user_id = $2
	`, conversationID, userID, seq)
	return err
}

func (r *ChatRepo) AddReaction(ctx context.Context, messageID, userID, emoji string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO message_reactions (message_id, user_id, emoji, created_at)
		VALUES ($1,$2,$3,NOW())
		ON CONFLICT DO NOTHING
	`, messageID, userID, emoji)
	return err
}

func (r *ChatRepo) RemoveReaction(ctx context.Context, messageID, userID, emoji string) error {
	_, err := r.db.Exec(ctx, `
		DELETE FROM message_reactions WHERE message_id = $1 AND user_id = $2 AND emoji = $3
	`, messageID, userID, emoji)
	return err
}

func (r *ChatRepo) AddContact(ctx context.Context, userID, contactUserID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO contacts (user_id, contact_user_id, created_at)
		VALUES ($1,$2,NOW())
		ON CONFLICT DO NOTHING
	`, userID, contactUserID)
	return err
}

func (r *ChatRepo) scanMessage(ctx context.Context, q string, args ...any) (domain.Message, error) {
	var m domain.Message
	err := r.db.QueryRow(ctx, q, args...).Scan(
		&m.ID, &m.ConversationID, &m.SenderID, &m.SenderDeviceID, &m.ClientMessageID, &m.Seq, &m.Body,
		&m.Envelope, &m.ReplyToID, &m.ForwardedFromID, &m.EditedAt, &m.DeletedForEveryoneAt, &m.CreatedAt,
		&m.MessageType, &m.MediaID, &m.ExpiresAt, &m.ViewOnce, &m.MentionedUserIDs, &m.LinkPreviewID,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Message{}, ErrNotFound
	}
	if m.ForwardedFromID != nil {
		m.Forwarded = true
	}
	return m, err
}

func scanMessages(rows pgx.Rows) ([]domain.Message, error) {
	out := make([]domain.Message, 0)
	for rows.Next() {
		var m domain.Message
		if err := rows.Scan(
			&m.ID, &m.ConversationID, &m.SenderID, &m.SenderDeviceID, &m.ClientMessageID, &m.Seq, &m.Body,
			&m.Envelope, &m.ReplyToID, &m.ForwardedFromID, &m.EditedAt, &m.DeletedForEveryoneAt, &m.CreatedAt,
			&m.MessageType, &m.MediaID, &m.ExpiresAt, &m.ViewOnce, &m.MentionedUserIDs, &m.LinkPreviewID,
		); err != nil {
			return nil, err
		}
		if m.ForwardedFromID != nil {
			m.Forwarded = true
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *ChatRepo) DisappearingSeconds(ctx context.Context, conversationID string) (int, error) {
	var secs int
	err := r.db.QueryRow(ctx, `
		SELECT COALESCE(disappearing_seconds, 0) FROM conversations WHERE id = $1
	`, conversationID).Scan(&secs)
	return secs, err
}

func (r *ChatRepo) IsE2EERequired(ctx context.Context, conversationID string) (bool, error) {
	var required bool
	err := r.db.QueryRow(ctx, `
		SELECT COALESCE(e2ee_required, false) FROM conversations WHERE id = $1
	`, conversationID).Scan(&required)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, nil
	}
	return required, err
}

func (r *ChatRepo) SetE2EERequired(ctx context.Context, conversationID string, required bool) error {
	_, err := r.db.Exec(ctx, `UPDATE conversations SET e2ee_required = $2 WHERE id = $1`, conversationID, required)
	return err
}

func (r *ChatRepo) IsMuted(ctx context.Context, conversationID, userID string) (bool, error) {
	var muted bool
	err := r.db.QueryRow(ctx, `
		SELECT COALESCE(muted_until > NOW(), false)
		FROM conversation_members
		WHERE conversation_id = $1 AND user_id = $2
	`, conversationID, userID).Scan(&muted)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, nil
	}
	return muted, err
}

func (r *ChatRepo) DeleteExpiredMessages(ctx context.Context, now time.Time, limit int) (int64, error) {
	tag, err := r.db.Exec(ctx, `
		DELETE FROM messages
		WHERE id IN (
			SELECT id FROM messages
			WHERE expires_at IS NOT NULL AND expires_at <= $1
			LIMIT $2
		)
	`, now, limit)
	if err != nil {
		return 0, err
	}
	return tag.RowsAffected(), nil
}

func (r *ChatRepo) ConsumeViewOnce(ctx context.Context, conversationID, readerID string, seq int64) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		UPDATE messages SET body = '', deleted_for_everyone_at = NOW(),
			deleted_body_placeholder = 'View once message'
		WHERE conversation_id = $1 AND seq <= $2 AND view_once = true
		  AND sender_id <> $3 AND deleted_for_everyone_at IS NULL
		RETURNING id::text
	`, conversationID, seq, readerID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var ids []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		ids = append(ids, id)
	}
	return ids, rows.Err()
}

func orderUsers(a, b string) (string, string) {
	if a < b {
		return a, b
	}
	return b, a
}
