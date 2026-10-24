package repository

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type ProfileRepo struct {
	db *pgxpool.Pool
}

func NewProfileRepo(db *pgxpool.Pool) *ProfileRepo {
	return &ProfileRepo{db: db}
}

func (r *ProfileRepo) Upsert(ctx context.Context, p domain.Profile) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO user_profiles (user_id, display_name, about, avatar_url, updated_at)
		VALUES ($1,$2,$3,$4,$5)
		ON CONFLICT (user_id) DO UPDATE
		SET display_name = EXCLUDED.display_name,
		    about = EXCLUDED.about,
		    avatar_url = EXCLUDED.avatar_url,
		    updated_at = EXCLUDED.updated_at
	`, p.UserID, p.DisplayName, p.About, p.AvatarURL, p.UpdatedAt)
	return err
}

func (r *ProfileRepo) ByUser(ctx context.Context, userID string) (domain.Profile, error) {
	var p domain.Profile
	err := r.db.QueryRow(ctx, `
		SELECT user_id, display_name, about, avatar_url, updated_at
		FROM user_profiles WHERE user_id = $1
	`, userID).Scan(&p.UserID, &p.DisplayName, &p.About, &p.AvatarURL, &p.UpdatedAt)
	return p, err
}

type PrivacyRepo struct {
	db *pgxpool.Pool
}

func NewPrivacyRepo(db *pgxpool.Pool) *PrivacyRepo {
	return &PrivacyRepo{db: db}
}

func (r *PrivacyRepo) EnsureDefault(ctx context.Context, userID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO privacy_settings (user_id) VALUES ($1)
		ON CONFLICT (user_id) DO NOTHING
	`, userID)
	return err
}

func (r *PrivacyRepo) ByUser(ctx context.Context, userID string) (domain.PrivacySettings, error) {
	var p domain.PrivacySettings
	err := r.db.QueryRow(ctx, `
		SELECT user_id, last_seen_visibility, read_receipts_enabled, profile_photo_visibility, add_permission,
			COALESCE(quiet_hours_enabled, false), COALESCE(quiet_hours_start, 1320), COALESCE(quiet_hours_end, 480),
			updated_at
		FROM privacy_settings WHERE user_id = $1
	`, userID).Scan(
		&p.UserID, &p.LastSeenVisibility, &p.ReadReceiptsEnabled, &p.ProfilePhotoVisibility, &p.AddPermission,
		&p.QuietHoursEnabled, &p.QuietHoursStart, &p.QuietHoursEnd, &p.UpdatedAt,
	)
	return p, err
}

func (r *PrivacyRepo) Update(ctx context.Context, p domain.PrivacySettings) error {
	p.UpdatedAt = time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		UPDATE privacy_settings SET
			last_seen_visibility = $2,
			read_receipts_enabled = $3,
			profile_photo_visibility = $4,
			add_permission = $5,
			quiet_hours_enabled = $6,
			quiet_hours_start = $7,
			quiet_hours_end = $8,
			updated_at = $9
		WHERE user_id = $1
	`, p.UserID, p.LastSeenVisibility, p.ReadReceiptsEnabled, p.ProfilePhotoVisibility, p.AddPermission,
		p.QuietHoursEnabled, p.QuietHoursStart, p.QuietHoursEnd, p.UpdatedAt)
	return err
}
