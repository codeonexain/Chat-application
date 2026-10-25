package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type HighImpactRepo struct {
	db *pgxpool.Pool
}

func NewHighImpactRepo(db *pgxpool.Pool) *HighImpactRepo {
	return &HighImpactRepo{db: db}
}

// --- Lists ---

func (r *HighImpactRepo) CreateList(ctx context.Context, list domain.ChatList, convIDs []string) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	_, err = tx.Exec(ctx, `
		INSERT INTO chat_lists (id, user_id, name, created_at) VALUES ($1,$2,$3,$4)
	`, list.ID, list.UserID, list.Name, list.CreatedAt)
	if err != nil {
		return err
	}
	for _, cid := range convIDs {
		if _, err := tx.Exec(ctx, `
			INSERT INTO chat_list_members (list_id, conversation_id) VALUES ($1,$2)
			ON CONFLICT DO NOTHING
		`, list.ID, cid); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}

func (r *HighImpactRepo) ListLists(ctx context.Context, userID string) ([]domain.ChatList, error) {
	rows, err := r.db.Query(ctx, `
		SELECT l.id, l.user_id::text, l.name, l.created_at,
			(SELECT COUNT(*) FROM chat_list_members m WHERE m.list_id = l.id)
		FROM chat_lists l WHERE l.user_id = $1 ORDER BY l.created_at DESC
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ChatList, 0)
	for rows.Next() {
		var l domain.ChatList
		if err := rows.Scan(&l.ID, &l.UserID, &l.Name, &l.CreatedAt, &l.Count); err != nil {
			return nil, err
		}
		out = append(out, l)
	}
	return out, rows.Err()
}

func (r *HighImpactRepo) ListConversationIDs(ctx context.Context, listID, userID string) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		SELECT m.conversation_id::text FROM chat_list_members m
		JOIN chat_lists l ON l.id = m.list_id
		WHERE m.list_id = $1 AND l.user_id = $2
	`, listID, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]string, 0)
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

func (r *HighImpactRepo) DeleteList(ctx context.Context, listID, userID string) error {
	tag, err := r.db.Exec(ctx, `DELETE FROM chat_lists WHERE id = $1 AND user_id = $2`, listID, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

// --- Scheduled ---

func (r *HighImpactRepo) CreateScheduledMessage(ctx context.Context, m domain.ScheduledMessage) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO scheduled_messages
			(id, user_id, conversation_id, body, message_type, run_at, status, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, m.ID, m.UserID, m.ConversationID, m.Body, m.MessageType, m.RunAt, m.Status, m.CreatedAt)
	return err
}

func (r *HighImpactRepo) ListScheduledMessages(ctx context.Context, userID string) ([]domain.ScheduledMessage, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, user_id::text, conversation_id::text, body, message_type, run_at, status, created_at, sent_message_id
		FROM scheduled_messages WHERE user_id = $1 AND status = 'pending'
		ORDER BY run_at ASC LIMIT 100
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ScheduledMessage, 0)
	for rows.Next() {
		var m domain.ScheduledMessage
		if err := rows.Scan(&m.ID, &m.UserID, &m.ConversationID, &m.Body, &m.MessageType, &m.RunAt, &m.Status, &m.CreatedAt, &m.SentMessageID); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *HighImpactRepo) CancelScheduledMessage(ctx context.Context, id, userID string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE scheduled_messages SET status = 'cancelled'
		WHERE id = $1 AND user_id = $2 AND status = 'pending'
	`, id, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *HighImpactRepo) DueScheduledMessages(ctx context.Context, now time.Time, limit int) ([]domain.ScheduledMessage, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, user_id::text, conversation_id::text, body, message_type, run_at, status, created_at, sent_message_id
		FROM scheduled_messages WHERE status = 'pending' AND run_at <= $1
		ORDER BY run_at ASC LIMIT $2
	`, now, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ScheduledMessage, 0)
	for rows.Next() {
		var m domain.ScheduledMessage
		if err := rows.Scan(&m.ID, &m.UserID, &m.ConversationID, &m.Body, &m.MessageType, &m.RunAt, &m.Status, &m.CreatedAt, &m.SentMessageID); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *HighImpactRepo) MarkScheduledSent(ctx context.Context, id, messageID string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE scheduled_messages SET status = 'sent', sent_message_id = $2 WHERE id = $1
	`, id, messageID)
	return err
}

func (r *HighImpactRepo) CreateScheduledCall(ctx context.Context, c domain.ScheduledCall) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO scheduled_calls (id, user_id, conversation_id, kind, run_at, status, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7)
	`, c.ID, c.UserID, c.ConversationID, c.Kind, c.RunAt, c.Status, c.CreatedAt)
	return err
}

func (r *HighImpactRepo) ListScheduledCalls(ctx context.Context, userID string) ([]domain.ScheduledCall, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, user_id::text, conversation_id::text, kind, run_at, status, created_at
		FROM scheduled_calls WHERE user_id = $1 AND status = 'pending'
		ORDER BY run_at ASC LIMIT 50
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ScheduledCall, 0)
	for rows.Next() {
		var c domain.ScheduledCall
		if err := rows.Scan(&c.ID, &c.UserID, &c.ConversationID, &c.Kind, &c.RunAt, &c.Status, &c.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (r *HighImpactRepo) CancelScheduledCall(ctx context.Context, id, userID string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE scheduled_calls SET status = 'cancelled'
		WHERE id = $1 AND user_id = $2 AND status = 'pending'
	`, id, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

// --- Events / announcements ---

func (r *HighImpactRepo) CreateEvent(ctx context.Context, e domain.CommunityEvent) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO community_events
			(id, community_id, creator_id, title, description, starts_at, ends_at, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, e.ID, e.CommunityID, e.CreatorID, e.Title, e.Description, e.StartsAt, e.EndsAt, e.CreatedAt)
	return err
}

func (r *HighImpactRepo) ListEvents(ctx context.Context, communityID, userID string) ([]domain.CommunityEvent, error) {
	rows, err := r.db.Query(ctx, `
		SELECT e.id, e.community_id::text, e.creator_id::text, e.title, e.description,
			e.starts_at, e.ends_at, e.created_at,
			COALESCE((SELECT response FROM community_event_rsvps r WHERE r.event_id = e.id AND r.user_id = $2), ''),
			(SELECT COUNT(*) FROM community_event_rsvps r WHERE r.event_id = e.id AND r.response = 'going'),
			(SELECT COUNT(*) FROM community_event_rsvps r WHERE r.event_id = e.id AND r.response = 'maybe')
		FROM community_events e
		WHERE e.community_id = $1
		ORDER BY e.starts_at ASC LIMIT 50
	`, communityID, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.CommunityEvent, 0)
	for rows.Next() {
		var e domain.CommunityEvent
		if err := rows.Scan(&e.ID, &e.CommunityID, &e.CreatorID, &e.Title, &e.Description,
			&e.StartsAt, &e.EndsAt, &e.CreatedAt, &e.MyRSVP, &e.Going, &e.Maybe); err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

func (r *HighImpactRepo) RSVP(ctx context.Context, eventID, userID, response string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO community_event_rsvps (event_id, user_id, response, updated_at)
		VALUES ($1,$2,$3,now())
		ON CONFLICT (event_id, user_id) DO UPDATE SET response = EXCLUDED.response, updated_at = now()
	`, eventID, userID, response)
	return err
}

func (r *HighImpactRepo) CreateAnnouncement(ctx context.Context, a domain.CommunityAnnouncement) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO community_announcements (id, community_id, author_id, body, created_at)
		VALUES ($1,$2,$3,$4,$5)
	`, a.ID, a.CommunityID, a.AuthorID, a.Body, a.CreatedAt)
	return err
}

func (r *HighImpactRepo) ListAnnouncements(ctx context.Context, communityID string) ([]domain.CommunityAnnouncement, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, community_id::text, author_id::text, body, created_at
		FROM community_announcements WHERE community_id = $1
		ORDER BY created_at DESC LIMIT 50
	`, communityID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.CommunityAnnouncement, 0)
	for rows.Next() {
		var a domain.CommunityAnnouncement
		if err := rows.Scan(&a.ID, &a.CommunityID, &a.AuthorID, &a.Body, &a.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

// --- Voice rooms ---

func (r *HighImpactRepo) CreateVoiceRoom(ctx context.Context, room domain.VoiceRoom) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	_, err = tx.Exec(ctx, `
		INSERT INTO voice_rooms (id, conversation_id, created_by, title, status, created_at)
		VALUES ($1,$2,$3,$4,$5,$6)
	`, room.ID, room.ConversationID, room.CreatedBy, room.Title, room.Status, room.CreatedAt)
	if err != nil {
		return err
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO voice_room_participants (room_id, user_id, joined_at)
		VALUES ($1,$2,$3)
	`, room.ID, room.CreatedBy, room.CreatedAt)
	if err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (r *HighImpactRepo) JoinVoiceRoom(ctx context.Context, roomID, userID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO voice_room_participants (room_id, user_id, joined_at)
		VALUES ($1,$2,now())
		ON CONFLICT (room_id, user_id) DO UPDATE SET left_at = NULL, joined_at = now()
	`, roomID, userID)
	return err
}

func (r *HighImpactRepo) LeaveVoiceRoom(ctx context.Context, roomID, userID string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE voice_room_participants SET left_at = now()
		WHERE room_id = $1 AND user_id = $2 AND left_at IS NULL
	`, roomID, userID)
	return err
}

func (r *HighImpactRepo) VoiceRoomByID(ctx context.Context, roomID string) (domain.VoiceRoom, error) {
	var room domain.VoiceRoom
	err := r.db.QueryRow(ctx, `
		SELECT id, conversation_id::text, created_by::text, title, status, created_at
		FROM voice_rooms WHERE id = $1
	`, roomID).Scan(&room.ID, &room.ConversationID, &room.CreatedBy, &room.Title, &room.Status, &room.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.VoiceRoom{}, ErrNotFound
	}
	if err != nil {
		return domain.VoiceRoom{}, err
	}
	return r.attachVoiceParticipants(ctx, room)
}

func (r *HighImpactRepo) ActiveVoiceRoom(ctx context.Context, conversationID string) (domain.VoiceRoom, error) {
	var room domain.VoiceRoom
	err := r.db.QueryRow(ctx, `
		SELECT id, conversation_id::text, created_by::text, title, status, created_at
		FROM voice_rooms WHERE conversation_id = $1 AND status = 'open'
		ORDER BY created_at DESC LIMIT 1
	`, conversationID).Scan(&room.ID, &room.ConversationID, &room.CreatedBy, &room.Title, &room.Status, &room.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.VoiceRoom{}, ErrNotFound
	}
	if err != nil {
		return domain.VoiceRoom{}, err
	}
	return r.attachVoiceParticipants(ctx, room)
}

func (r *HighImpactRepo) attachVoiceParticipants(ctx context.Context, room domain.VoiceRoom) (domain.VoiceRoom, error) {
	rows, err := r.db.Query(ctx, `
		SELECT user_id::text FROM voice_room_participants
		WHERE room_id = $1 AND left_at IS NULL
	`, room.ID)
	if err != nil {
		return room, err
	}
	defer rows.Close()
	room.Participants = make([]string, 0)
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return room, err
		}
		room.Participants = append(room.Participants, id)
	}
	return room, rows.Err()
}

func (r *HighImpactRepo) CloseVoiceRoom(ctx context.Context, roomID, userID string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE voice_rooms SET status = 'closed', closed_at = now()
		WHERE id = $1 AND created_by = $2 AND status = 'open'
	`, roomID, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

// --- Call participants / links ---

func (r *HighImpactRepo) AddCallParticipant(ctx context.Context, callID, userID, role, status string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO call_participants (call_id, user_id, role, status, joined_at)
		VALUES ($1,$2,$3,$4, CASE WHEN $4 = 'accepted' THEN now() ELSE NULL END)
		ON CONFLICT (call_id, user_id) DO UPDATE SET status = EXCLUDED.status,
			joined_at = COALESCE(call_participants.joined_at, EXCLUDED.joined_at)
	`, callID, userID, role, status)
	return err
}

func (r *HighImpactRepo) SetCallLink(ctx context.Context, callID, token string) error {
	_, err := r.db.Exec(ctx, `UPDATE call_sessions SET link_token = $2, is_group = TRUE WHERE id = $1`, callID, token)
	return err
}

func (r *HighImpactRepo) CallByLink(ctx context.Context, token string) (domain.CallSession, error) {
	var c domain.CallSession
	err := r.db.QueryRow(ctx, `
		SELECT id, conversation_id::text, caller_id::text, callee_id::text, kind, status, sdp_offer, sdp_answer, created_at, ended_at
		FROM call_sessions WHERE link_token = $1
	`, token).Scan(&c.ID, &c.ConversationID, &c.CallerID, &c.CalleeID, &c.Kind, &c.Status, &c.SDPOffer, &c.SDPAnswer, &c.CreatedAt, &c.EndedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.CallSession{}, ErrNotFound
	}
	return c, err
}

func (r *HighImpactRepo) MarkGroupCall(ctx context.Context, callID string) error {
	_, err := r.db.Exec(ctx, `UPDATE call_sessions SET is_group = TRUE WHERE id = $1`, callID)
	return err
}

// --- Channel reactions ---

func (r *HighImpactRepo) ReactChannelPost(ctx context.Context, postID, userID, emoji string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO channel_post_reactions (post_id, user_id, emoji, created_at)
		VALUES ($1,$2,$3,now())
		ON CONFLICT (post_id, user_id) DO UPDATE SET emoji = EXCLUDED.emoji, created_at = now()
	`, postID, userID, emoji)
	return err
}

func (r *HighImpactRepo) ChannelPostReactions(ctx context.Context, postID string) (map[string]int, error) {
	rows, err := r.db.Query(ctx, `
		SELECT emoji, COUNT(*) FROM channel_post_reactions WHERE post_id = $1 GROUP BY emoji
	`, postID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]int{}
	for rows.Next() {
		var e string
		var n int
		if err := rows.Scan(&e, &n); err != nil {
			return nil, err
		}
		out[e] = n
	}
	return out, rows.Err()
}

// --- Companion sync cursor ---

func (r *HighImpactRepo) UpsertSyncCursor(ctx context.Context, deviceID, userID string, seq int64) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO device_sync_cursors (device_id, user_id, last_seq, updated_at)
		VALUES ($1,$2,$3,now())
		ON CONFLICT (device_id) DO UPDATE SET last_seq = GREATEST(device_sync_cursors.last_seq, EXCLUDED.last_seq), updated_at = now()
	`, deviceID, userID, seq)
	return err
}

func (r *HighImpactRepo) SyncCursor(ctx context.Context, deviceID string) (int64, error) {
	var seq int64
	err := r.db.QueryRow(ctx, `SELECT last_seq FROM device_sync_cursors WHERE device_id = $1`, deviceID).Scan(&seq)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, nil
	}
	return seq, err
}

// --- Storage: hide media messages locally via message_hides pattern reuse ---

func (r *HighImpactRepo) ClearConversationMedia(ctx context.Context, conversationID, userID string) (int64, error) {
	tag, err := r.db.Exec(ctx, `
		INSERT INTO message_hides (user_id, message_id, created_at)
		SELECT $2, m.id, now()
		FROM messages m
		WHERE m.conversation_id = $1 AND m.media_id IS NOT NULL
		ON CONFLICT DO NOTHING
	`, conversationID, userID)
	if err != nil {
		return 0, err
	}
	return tag.RowsAffected(), nil
}
