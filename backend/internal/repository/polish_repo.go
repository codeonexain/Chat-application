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

type PolishRepo struct {
	db *pgxpool.Pool
}

func NewPolishRepo(db *pgxpool.Pool) *PolishRepo {
	return &PolishRepo{db: db}
}

func (r *PolishRepo) UpsertPrivacy(ctx context.Context, userID string, p domain.ConversationPrivacy) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_privacy (
			conversation_id, restricted, block_export, block_linked_devices,
			disable_ai, prevent_gallery_save, updated_by, updated_at
		) VALUES ($1,$2,$3,$4,$5,$6,$7,now())
		ON CONFLICT (conversation_id) DO UPDATE SET
			restricted = EXCLUDED.restricted,
			block_export = EXCLUDED.block_export,
			block_linked_devices = EXCLUDED.block_linked_devices,
			disable_ai = EXCLUDED.disable_ai,
			prevent_gallery_save = EXCLUDED.prevent_gallery_save,
			updated_by = EXCLUDED.updated_by,
			updated_at = now()
	`, p.ConversationID, p.Restricted, p.BlockExport, p.BlockLinkedDevices,
		p.DisableAI, p.PreventGallerySave, userID)
	return err
}

func (r *PolishRepo) GetPrivacy(ctx context.Context, conversationID string) (domain.ConversationPrivacy, error) {
	var p domain.ConversationPrivacy
	err := r.db.QueryRow(ctx, `
		SELECT conversation_id::text, restricted, block_export, block_linked_devices,
			disable_ai, prevent_gallery_save, updated_at
		FROM conversation_privacy WHERE conversation_id = $1
	`, conversationID).Scan(
		&p.ConversationID, &p.Restricted, &p.BlockExport, &p.BlockLinkedDevices,
		&p.DisableAI, &p.PreventGallerySave, &p.UpdatedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.ConversationPrivacy{ConversationID: conversationID}, nil
	}
	return p, err
}

func (r *PolishRepo) ListThemePresets(ctx context.Context) ([]domain.ThemePreset, error) {
	rows, err := r.db.Query(ctx, `
		SELECT key, name, wallpaper_url, bubble_mine, bubble_theirs, accent, pattern
		FROM theme_presets ORDER BY name ASC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ThemePreset, 0)
	for rows.Next() {
		var t domain.ThemePreset
		if err := rows.Scan(&t.Key, &t.Name, &t.WallpaperURL, &t.BubbleMine, &t.BubbleTheirs, &t.Accent, &t.Pattern); err != nil {
			return nil, err
		}
		out = append(out, t)
	}
	return out, rows.Err()
}

func (r *PolishRepo) ApplyThemePreset(ctx context.Context, userID, conversationID, key string) (domain.ConversationTheme, error) {
	var preset domain.ThemePreset
	err := r.db.QueryRow(ctx, `
		SELECT key, name, wallpaper_url, bubble_mine, bubble_theirs, accent, pattern
		FROM theme_presets WHERE key = $1
	`, key).Scan(&preset.Key, &preset.Name, &preset.WallpaperURL, &preset.BubbleMine, &preset.BubbleTheirs, &preset.Accent, &preset.Pattern)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.ConversationTheme{}, ErrNotFound
	}
	if err != nil {
		return domain.ConversationTheme{}, err
	}
	_, err = r.db.Exec(ctx, `
		INSERT INTO conversation_themes (
			user_id, conversation_id, wallpaper_key, wallpaper_url, bubble_tint,
			bubble_mine, bubble_theirs, accent, pattern, updated_at
		) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,now())
		ON CONFLICT (user_id, conversation_id) DO UPDATE SET
			wallpaper_key = EXCLUDED.wallpaper_key,
			wallpaper_url = EXCLUDED.wallpaper_url,
			bubble_tint = EXCLUDED.bubble_tint,
			bubble_mine = EXCLUDED.bubble_mine,
			bubble_theirs = EXCLUDED.bubble_theirs,
			accent = EXCLUDED.accent,
			pattern = EXCLUDED.pattern,
			updated_at = now()
	`, userID, conversationID, preset.Key, preset.WallpaperURL, preset.Accent,
		preset.BubbleMine, preset.BubbleTheirs, preset.Accent, preset.Pattern)
	if err != nil {
		return domain.ConversationTheme{}, err
	}
	return domain.ConversationTheme{
		ConversationID: conversationID,
		WallpaperKey:   preset.Key,
		WallpaperURL:   preset.WallpaperURL,
		BubbleTint:     preset.Accent,
		BubbleMine:     preset.BubbleMine,
		BubbleTheirs:   preset.BubbleTheirs,
		Accent:         preset.Accent,
		Pattern:        preset.Pattern,
		UpdatedAt:      time.Now().UTC(),
	}, nil
}

func (r *PolishRepo) CreateTransfer(ctx context.Context, userID, id, codeHash, hint string, payload map[string]any, expires time.Time) error {
	raw, _ := json.Marshal(payload)
	_, err := r.db.Exec(ctx, `
		INSERT INTO transfer_packages (id, user_id, code_hash, code_hint, payload, status, created_at, expires_at)
		VALUES ($1,$2,$3,$4,$5,'ready',now(),$6)
	`, id, userID, codeHash, hint, raw, expires)
	return err
}

func (r *PolishRepo) RedeemTransfer(ctx context.Context, codeHash, deviceLabel string) (domain.TransferPackage, error) {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return domain.TransferPackage{}, err
	}
	defer tx.Rollback(ctx)
	var exp domain.TransferPackage
	var raw []byte
	var expires time.Time
	err = tx.QueryRow(ctx, `
		SELECT id, code_hint, status, payload, created_at, expires_at
		FROM transfer_packages WHERE code_hash = $1 FOR UPDATE
	`, codeHash).Scan(&exp.ID, &exp.CodeHint, &exp.Status, &raw, &exp.CreatedAt, &expires)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.TransferPackage{}, ErrNotFound
	}
	if err != nil {
		return domain.TransferPackage{}, err
	}
	exp.ExpiresAt = expires
	if exp.Status != "ready" || time.Now().UTC().After(expires) {
		return domain.TransferPackage{}, ErrNotFound
	}
	_ = json.Unmarshal(raw, &exp.Payload)
	_, err = tx.Exec(ctx, `
		UPDATE transfer_packages SET status = 'redeemed', redeemed_at = now(), redeemed_by_device = $2
		WHERE id = $1
	`, exp.ID, deviceLabel)
	if err != nil {
		return domain.TransferPackage{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.TransferPackage{}, err
	}
	exp.Status = "redeemed"
	return exp, nil
}

func (r *PolishRepo) AddHighlight(ctx context.Context, h domain.ConversationHighlight) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO conversation_highlights (id, conversation_id, message_id, created_by, note, created_at)
		VALUES ($1,$2,$3,$4,$5,$6)
		ON CONFLICT (conversation_id, message_id) DO UPDATE SET note = EXCLUDED.note
	`, h.ID, h.ConversationID, h.MessageID, h.CreatedBy, h.Note, h.CreatedAt)
	return err
}

func (r *PolishRepo) ListHighlights(ctx context.Context, conversationID string) ([]domain.ConversationHighlight, error) {
	rows, err := r.db.Query(ctx, `
		SELECT h.id, h.conversation_id::text, h.message_id::text, h.created_by::text, h.note, h.created_at,
			LEFT(COALESCE(m.body, ''), 120)
		FROM conversation_highlights h
		JOIN messages m ON m.id = h.message_id
		WHERE h.conversation_id = $1
		ORDER BY h.created_at DESC LIMIT 50
	`, conversationID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.ConversationHighlight, 0)
	for rows.Next() {
		var h domain.ConversationHighlight
		if err := rows.Scan(&h.ID, &h.ConversationID, &h.MessageID, &h.CreatedBy, &h.Note, &h.CreatedAt, &h.BodyPreview); err != nil {
			return nil, err
		}
		out = append(out, h)
	}
	return out, rows.Err()
}

func (r *PolishRepo) RemoveHighlight(ctx context.Context, conversationID, highlightID, userID string) error {
	tag, err := r.db.Exec(ctx, `
		DELETE FROM conversation_highlights
		WHERE id = $1 AND conversation_id = $2 AND created_by = $3
	`, highlightID, conversationID, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *PolishRepo) RecordViewOnceOpen(ctx context.Context, messageID, viewerID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO view_once_opens (message_id, viewer_id, opened_at)
		VALUES ($1,$2,now())
		ON CONFLICT DO NOTHING
	`, messageID, viewerID)
	return err
}

func (r *PolishRepo) CreateStickerMaker(ctx context.Context, item domain.StickerMakerItem) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO sticker_maker_items (
			id, user_id, kind, source_media_id, result_media_id, image_url, emoji, frames, status, created_at
		) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)
	`, item.ID, item.UserID, item.Kind, item.SourceMediaID, item.ResultMediaID, item.ImageURL,
		item.Emoji, item.Frames, item.Status, item.CreatedAt)
	return err
}

func (r *PolishRepo) ListStickerMaker(ctx context.Context, userID string) ([]domain.StickerMakerItem, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, user_id::text, kind, source_media_id::text, result_media_id::text,
			image_url, emoji, frames, status, created_at
		FROM sticker_maker_items WHERE user_id = $1 ORDER BY created_at DESC LIMIT 50
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.StickerMakerItem, 0)
	for rows.Next() {
		var it domain.StickerMakerItem
		var src, res *string
		if err := rows.Scan(&it.ID, &it.UserID, &it.Kind, &src, &res, &it.ImageURL, &it.Emoji, &it.Frames, &it.Status, &it.CreatedAt); err != nil {
			return nil, err
		}
		it.SourceMediaID = src
		it.ResultMediaID = res
		out = append(out, it)
	}
	return out, rows.Err()
}

func (r *PolishRepo) PollOptionVoters(ctx context.Context, messageID string) ([]domain.PollOptionVoters, error) {
	rows, err := r.db.Query(ctx, `
		SELECT o.id::text, o.label, o.position
		FROM poll_options o
		WHERE o.message_id = $1
		ORDER BY o.position ASC
	`, messageID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.PollOptionVoters, 0)
	for rows.Next() {
		var o domain.PollOptionVoters
		var pos int
		if err := rows.Scan(&o.OptionID, &o.Label, &pos); err != nil {
			return nil, err
		}
		o.UserIDs = []string{}
		out = append(out, o)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for i := range out {
		vrows, err := r.db.Query(ctx, `
			SELECT user_id::text FROM poll_votes WHERE option_id = $1 ORDER BY created_at ASC
		`, out[i].OptionID)
		if err != nil {
			return nil, err
		}
		for vrows.Next() {
			var uid string
			if err := vrows.Scan(&uid); err != nil {
				vrows.Close()
				return nil, err
			}
			out[i].UserIDs = append(out[i].UserIDs, uid)
		}
		vrows.Close()
		out[i].Votes = int64(len(out[i].UserIDs))
	}
	return out, nil
}

func (r *PolishRepo) UpdateMissedNoteMeta(ctx context.Context, id string, durationMs int, transcript string) error {
	_, err := r.db.Exec(ctx, `
		UPDATE missed_call_notes SET duration_ms = $2, transcript = $3 WHERE id = $1
	`, id, durationMs, transcript)
	return err
}
