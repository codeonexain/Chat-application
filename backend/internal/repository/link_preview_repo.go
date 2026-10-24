package repository

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type LinkPreviewRepo struct{ db *pgxpool.Pool }

func NewLinkPreviewRepo(db *pgxpool.Pool) *LinkPreviewRepo {
	return &LinkPreviewRepo{db: db}
}

func (r *LinkPreviewRepo) ByURLHash(ctx context.Context, hash string) (domain.LinkPreview, error) {
	var p domain.LinkPreview
	err := r.db.QueryRow(ctx, `
		SELECT id::text, url_hash, canonical_url, title, description, image_url, status, fetched_at, expires_at
		FROM link_previews WHERE url_hash = $1
	`, hash).Scan(&p.ID, &p.URLHash, &p.CanonicalURL, &p.Title, &p.Description, &p.ImageURL,
		&p.Status, &p.FetchedAt, &p.ExpiresAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.LinkPreview{}, ErrNotFound
	}
	return p, err
}

func (r *LinkPreviewRepo) ByID(ctx context.Context, id string) (domain.LinkPreview, error) {
	var p domain.LinkPreview
	err := r.db.QueryRow(ctx, `
		SELECT id::text, url_hash, canonical_url, title, description, image_url, status, fetched_at, expires_at
		FROM link_previews WHERE id = $1
	`, id).Scan(&p.ID, &p.URLHash, &p.CanonicalURL, &p.Title, &p.Description, &p.ImageURL,
		&p.Status, &p.FetchedAt, &p.ExpiresAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.LinkPreview{}, ErrNotFound
	}
	return p, err
}

func (r *LinkPreviewRepo) Upsert(ctx context.Context, p domain.LinkPreview) (domain.LinkPreview, error) {
	if p.ID == "" {
		p.ID = uuid.NewString()
	}
	_, err := r.db.Exec(ctx, `
		INSERT INTO link_previews (id, url_hash, canonical_url, title, description, image_url, status, fetched_at, expires_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
		ON CONFLICT (url_hash) DO UPDATE SET
			canonical_url = EXCLUDED.canonical_url,
			title = EXCLUDED.title,
			description = EXCLUDED.description,
			image_url = EXCLUDED.image_url,
			status = EXCLUDED.status,
			fetched_at = EXCLUDED.fetched_at,
			expires_at = EXCLUDED.expires_at
	`, p.ID, p.URLHash, p.CanonicalURL, p.Title, p.Description, p.ImageURL, p.Status, p.FetchedAt, p.ExpiresAt)
	if err != nil {
		return domain.LinkPreview{}, err
	}
	return r.ByURLHash(ctx, p.URLHash)
}

func (r *LinkPreviewRepo) FreshTTL() time.Duration { return 24 * time.Hour }
