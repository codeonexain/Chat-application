package repository

import (
	"context"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type StickerRepo struct {
	db *pgxpool.Pool
}

func NewStickerRepo(db *pgxpool.Pool) *StickerRepo {
	return &StickerRepo{db: db}
}

func (r *StickerRepo) ListPacks(ctx context.Context) ([]domain.StickerPack, error) {
	rows, err := r.db.Query(ctx, `
		SELECT id, name, publisher FROM sticker_packs ORDER BY name
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.StickerPack, 0)
	for rows.Next() {
		var p domain.StickerPack
		if err := rows.Scan(&p.ID, &p.Name, &p.Publisher); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (r *StickerRepo) PackWithStickers(ctx context.Context, packID string) (domain.StickerPack, error) {
	var p domain.StickerPack
	err := r.db.QueryRow(ctx, `
		SELECT id, name, publisher FROM sticker_packs WHERE id = $1
	`, packID).Scan(&p.ID, &p.Name, &p.Publisher)
	if err != nil {
		return domain.StickerPack{}, err
	}
	rows, err := r.db.Query(ctx, `
		SELECT id, pack_id, emoji, COALESCE(image_url, ''), sort_order FROM stickers
		WHERE pack_id = $1 ORDER BY sort_order
	`, packID)
	if err != nil {
		return domain.StickerPack{}, err
	}
	defer rows.Close()
	p.Stickers = make([]domain.Sticker, 0)
	for rows.Next() {
		var s domain.Sticker
		if err := rows.Scan(&s.ID, &s.PackID, &s.Emoji, &s.ImageURL, &s.SortOrder); err != nil {
			return domain.StickerPack{}, err
		}
		p.Stickers = append(p.Stickers, s)
	}
	return p, rows.Err()
}

func (r *StickerRepo) StickerByID(ctx context.Context, id string) (domain.Sticker, error) {
	var s domain.Sticker
	err := r.db.QueryRow(ctx, `
		SELECT id, pack_id, emoji, COALESCE(image_url, ''), sort_order FROM stickers WHERE id = $1
	`, id).Scan(&s.ID, &s.PackID, &s.Emoji, &s.ImageURL, &s.SortOrder)
	return s, err
}
