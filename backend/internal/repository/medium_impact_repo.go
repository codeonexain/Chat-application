package repository

import (
	"context"
	"encoding/json"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type MediumImpactRepo struct {
	db *pgxpool.Pool
}

func NewMediumImpactRepo(db *pgxpool.Pool) *MediumImpactRepo {
	return &MediumImpactRepo{db: db}
}

func (r *MediumImpactRepo) InsertEditHistory(ctx context.Context, rev domain.MessageEditRevision) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO message_edit_history (id, message_id, editor_id, previous_body, edited_at)
		VALUES ($1,$2,$3,$4,$5)
	`, rev.ID, rev.MessageID, rev.EditorID, rev.PreviousBody, rev.EditedAt)
	return err
}

func (r *MediumImpactRepo) ListEditHistory(ctx context.Context, messageID string) ([]domain.MessageEditRevision, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, message_id::text, editor_id::text, previous_body, edited_at
		FROM message_edit_history WHERE message_id = $1 ORDER BY edited_at DESC LIMIT 50
	`, messageID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.MessageEditRevision, 0)
	for rows.Next() {
		var rev domain.MessageEditRevision
		if err := rows.Scan(&rev.ID, &rev.MessageID, &rev.EditorID, &rev.PreviousBody, &rev.EditedAt); err != nil {
			return nil, err
		}
		out = append(out, rev)
	}
	return out, rows.Err()
}

func (r *MediumImpactRepo) MessageRecipients(ctx context.Context, messageID string) ([]domain.MessageRecipient, error) {
	rows, err := r.db.Query(ctx, `
		SELECT md.recipient_user_id::text, COALESCE(p.display_name, u.email, ''), md.state::text, md.updated_at
		FROM message_delivery md
		JOIN users u ON u.id = md.recipient_user_id
		LEFT JOIN user_profiles p ON p.user_id = u.id
		WHERE md.message_id = $1
		ORDER BY md.updated_at ASC
	`, messageID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.MessageRecipient, 0)
	for rows.Next() {
		var rec domain.MessageRecipient
		if err := rows.Scan(&rec.UserID, &rec.Name, &rec.State, &rec.UpdatedAt); err != nil {
			return nil, err
		}
		out = append(out, rec)
	}
	return out, rows.Err()
}

func (r *MediumImpactRepo) UpsertTheme(ctx context.Context, userID string, t domain.ConversationTheme) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_themes (user_id, conversation_id, wallpaper_key, wallpaper_url, bubble_tint, updated_at)
		VALUES ($1,$2,$3,$4,$5,now())
		ON CONFLICT (user_id, conversation_id) DO UPDATE SET
			wallpaper_key = EXCLUDED.wallpaper_key,
			wallpaper_url = EXCLUDED.wallpaper_url,
			bubble_tint = EXCLUDED.bubble_tint,
			updated_at = now()
	`, userID, t.ConversationID, t.WallpaperKey, t.WallpaperURL, t.BubbleTint)
	return err
}

func (r *MediumImpactRepo) GetTheme(ctx context.Context, userID, conversationID string) (domain.ConversationTheme, error) {
	var t domain.ConversationTheme
	err := r.db.QueryRow(ctx, `
		SELECT conversation_id::text, wallpaper_key, wallpaper_url, bubble_tint,
			COALESCE(bubble_mine, ''), COALESCE(bubble_theirs, ''),
			COALESCE(accent, ''), COALESCE(pattern, ''), updated_at
		FROM conversation_themes WHERE user_id = $1 AND conversation_id = $2
	`, userID, conversationID).Scan(
		&t.ConversationID, &t.WallpaperKey, &t.WallpaperURL, &t.BubbleTint,
		&t.BubbleMine, &t.BubbleTheirs, &t.Accent, &t.Pattern, &t.UpdatedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.ConversationTheme{
			ConversationID: conversationID, WallpaperKey: "default",
		}, nil
	}
	return t, err
}

func (r *MediumImpactRepo) CreateBroadcast(ctx context.Context, list domain.BroadcastList, memberIDs []string) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	_, err = tx.Exec(ctx, `
		INSERT INTO broadcast_lists (id, user_id, name, created_at) VALUES ($1,$2,$3,$4)
	`, list.ID, list.UserID, list.Name, list.CreatedAt)
	if err != nil {
		return err
	}
	for _, mid := range memberIDs {
		if _, err := tx.Exec(ctx, `
			INSERT INTO broadcast_list_members (list_id, peer_user_id) VALUES ($1,$2)
			ON CONFLICT DO NOTHING
		`, list.ID, mid); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}

func (r *MediumImpactRepo) ListBroadcasts(ctx context.Context, userID string) ([]domain.BroadcastList, error) {
	rows, err := r.db.Query(ctx, `
		SELECT b.id, b.user_id::text, b.name, b.created_at,
			(SELECT COUNT(*) FROM broadcast_list_members m WHERE m.list_id = b.id)
		FROM broadcast_lists b WHERE b.user_id = $1 ORDER BY b.created_at DESC
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.BroadcastList, 0)
	for rows.Next() {
		var b domain.BroadcastList
		if err := rows.Scan(&b.ID, &b.UserID, &b.Name, &b.CreatedAt, &b.Count); err != nil {
			return nil, err
		}
		out = append(out, b)
	}
	return out, rows.Err()
}

func (r *MediumImpactRepo) BroadcastMembers(ctx context.Context, listID, userID string) ([]string, error) {
	var owner string
	if err := r.db.QueryRow(ctx, `SELECT user_id::text FROM broadcast_lists WHERE id = $1`, listID).Scan(&owner); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	if owner != userID {
		return nil, ErrNotFound
	}
	rows, err := r.db.Query(ctx, `
		SELECT peer_user_id::text FROM broadcast_list_members WHERE list_id = $1
	`, listID)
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

func (r *MediumImpactRepo) DeleteBroadcast(ctx context.Context, listID, userID string) error {
	tag, err := r.db.Exec(ctx, `DELETE FROM broadcast_lists WHERE id = $1 AND user_id = $2`, listID, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *MediumImpactRepo) CreateConvEvent(ctx context.Context, e domain.ConversationEvent) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_calendar_events (id, conversation_id, creator_id, title, description, starts_at, ends_at, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
	`, e.ID, e.ConversationID, e.CreatorID, e.Title, e.Description, e.StartsAt, e.EndsAt, e.CreatedAt)
	return err
}

func (r *MediumImpactRepo) ListConvEvents(ctx context.Context, conversationID, userID string) ([]domain.ConversationEvent, error) {
	rows, err := r.db.Query(ctx, `
		SELECT e.id, e.conversation_id::text, e.creator_id::text, e.title, e.description,
			e.starts_at, e.ends_at, e.created_at,
			COALESCE(r.response, ''), COALESCE(r.plus_ones, 0),
			(SELECT COUNT(*) FROM conversation_calendar_event_rsvps x WHERE x.event_id = e.id AND x.response = 'going'),
			(SELECT COUNT(*) FROM conversation_calendar_event_rsvps x WHERE x.event_id = e.id AND x.response = 'maybe')
		FROM conversation_calendar_events e
		LEFT JOIN conversation_calendar_event_rsvps r ON r.event_id = e.id AND r.user_id = $2
		WHERE e.conversation_id = $1
		ORDER BY e.starts_at ASC
	`, conversationID, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ConversationEvent, 0)
	for rows.Next() {
		var e domain.ConversationEvent
		if err := rows.Scan(&e.ID, &e.ConversationID, &e.CreatorID, &e.Title, &e.Description,
			&e.StartsAt, &e.EndsAt, &e.CreatedAt, &e.MyRSVP, &e.PlusOnes, &e.Going, &e.Maybe); err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

func (r *MediumImpactRepo) RSVPConvEvent(ctx context.Context, eventID, userID, response string, plusOnes int) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_calendar_event_rsvps (event_id, user_id, response, plus_ones, updated_at)
		VALUES ($1,$2,$3,$4,now())
		ON CONFLICT (event_id, user_id) DO UPDATE SET response = EXCLUDED.response, plus_ones = EXCLUDED.plus_ones, updated_at = now()
	`, eventID, userID, response, plusOnes)
	return err
}

func (r *MediumImpactRepo) CreateMissedCallNote(ctx context.Context, n domain.MissedCallNote) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO missed_call_notes (id, call_id, sender_id, kind, media_id, body, created_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7)
	`, n.ID, n.CallID, n.SenderID, n.Kind, n.MediaID, n.Body, n.CreatedAt)
	return err
}

func (r *MediumImpactRepo) ListMissedCallNotes(ctx context.Context, callID string) ([]domain.MissedCallNote, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, call_id::text, sender_id::text, kind, media_id::text, body, created_at
		FROM missed_call_notes WHERE call_id = $1 ORDER BY created_at ASC
	`, callID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.MissedCallNote, 0)
	for rows.Next() {
		var n domain.MissedCallNote
		var media *string
		if err := rows.Scan(&n.ID, &n.CallID, &n.SenderID, &n.Kind, &media, &n.Body, &n.CreatedAt); err != nil {
			return nil, err
		}
		n.MediaID = media
		out = append(out, n)
	}
	return out, rows.Err()
}

func (r *MediumImpactRepo) LogCallLinkJoin(ctx context.Context, id, callID, userID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO call_link_joins (id, call_id, user_id, joined_at) VALUES ($1,$2,$3,now())
	`, id, callID, userID)
	return err
}

func (r *MediumImpactRepo) CreateUserSticker(ctx context.Context, s domain.UserSticker) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO user_stickers (id, user_id, emoji, media_id, image_url, created_at)
		VALUES ($1,$2,$3,$4,$5,$6)
	`, s.ID, s.UserID, s.Emoji, s.MediaID, s.ImageURL, s.CreatedAt)
	return err
}

func (r *MediumImpactRepo) ListUserStickers(ctx context.Context, userID string) ([]domain.UserSticker, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, user_id::text, emoji, media_id::text, image_url, created_at
		FROM user_stickers WHERE user_id = $1 ORDER BY created_at DESC LIMIT 100
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.UserSticker, 0)
	for rows.Next() {
		var s domain.UserSticker
		var media *string
		if err := rows.Scan(&s.ID, &s.UserID, &s.Emoji, &media, &s.ImageURL, &s.CreatedAt); err != nil {
			return nil, err
		}
		s.MediaID = media
		out = append(out, s)
	}
	return out, rows.Err()
}

func (r *MediumImpactRepo) ConversationStorage(ctx context.Context, conversationID string) (domain.ConversationStorage, error) {
	var s domain.ConversationStorage
	s.ConversationID = conversationID
	err := r.db.QueryRow(ctx, `
		SELECT
			COUNT(*)::bigint,
			COUNT(media_id)::bigint,
			COALESCE(SUM(COALESCE(mo.byte_size, 0)), 0)::bigint
		FROM messages m
		LEFT JOIN media_objects mo ON mo.id = m.media_id
		WHERE m.conversation_id = $1 AND m.deleted_for_everyone_at IS NULL
	`, conversationID).Scan(&s.MessageCount, &s.MediaCount, &s.ApproxBytes)
	return s, err
}

func (r *MediumImpactRepo) SaveChatExport(ctx context.Context, userID string, exp domain.ChatExport) error {
	raw, _ := json.Marshal(exp.Payload)
	_, err := r.db.Exec(ctx, `
		INSERT INTO chat_exports (id, user_id, conversation_id, status, payload, created_at)
		VALUES ($1,$2,$3,$4,$5,$6)
	`, exp.ID, userID, exp.ConversationID, exp.Status, raw, exp.CreatedAt)
	return err
}

func (r *MediumImpactRepo) GetChatExport(ctx context.Context, id, userID string) (domain.ChatExport, error) {
	var exp domain.ChatExport
	var raw []byte
	var owner string
	err := r.db.QueryRow(ctx, `
		SELECT id, user_id::text, conversation_id::text, status, payload, created_at
		FROM chat_exports WHERE id = $1
	`, id).Scan(&exp.ID, &owner, &exp.ConversationID, &exp.Status, &raw, &exp.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.ChatExport{}, ErrNotFound
	}
	if err != nil {
		return domain.ChatExport{}, err
	}
	if owner != userID {
		return domain.ChatExport{}, ErrNotFound
	}
	_ = json.Unmarshal(raw, &exp.Payload)
	return exp, nil
}

func (r *MediumImpactRepo) SuggestStickersByEmoji(ctx context.Context, emoji string) ([]domain.Sticker, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, pack_id, emoji, COALESCE(image_url, ''), sort_order
		FROM stickers WHERE emoji = $1 ORDER BY sort_order ASC LIMIT 24
	`, emoji)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Sticker, 0)
	for rows.Next() {
		var s domain.Sticker
		if err := rows.Scan(&s.ID, &s.PackID, &s.Emoji, &s.ImageURL, &s.SortOrder); err != nil {
			return nil, err
		}
		out = append(out, s)
	}
	return out, rows.Err()
}

// MessageCreatedAt used for edit window checks.
func (r *MediumImpactRepo) MessageMeta(ctx context.Context, messageID string) (senderID, conversationID string, createdAt time.Time, body string, viewOnce bool, editedAt *time.Time, err error) {
	err = r.db.QueryRow(ctx, `
		SELECT sender_id::text, conversation_id::text, created_at, body, COALESCE(view_once, false), edited_at
		FROM messages WHERE id = $1
	`, messageID).Scan(&senderID, &conversationID, &createdAt, &body, &viewOnce, &editedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		err = ErrNotFound
	}
	return
}
