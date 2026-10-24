package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type E2EERepo struct{ db *pgxpool.Pool }

func NewE2EERepo(db *pgxpool.Pool) *E2EERepo { return &E2EERepo{db: db} }

func (r *E2EERepo) UpsertBundle(ctx context.Context, b domain.DeviceKeyBundle) error {
	b.UpdatedAt = time.Now().UTC()
	_, err := r.db.Exec(ctx, `
		INSERT INTO device_key_bundles (
			device_id, identity_key, signed_prekey_id, signed_prekey, signed_prekey_sig, registration_id, updated_at
		) VALUES ($1,$2,$3,$4,$5,$6,$7)
		ON CONFLICT (device_id) DO UPDATE SET
			identity_key = EXCLUDED.identity_key,
			signed_prekey_id = EXCLUDED.signed_prekey_id,
			signed_prekey = EXCLUDED.signed_prekey,
			signed_prekey_sig = EXCLUDED.signed_prekey_sig,
			registration_id = EXCLUDED.registration_id,
			updated_at = EXCLUDED.updated_at
	`, b.DeviceID, b.IdentityKey, b.SignedPrekeyID, b.SignedPrekey, b.SignedPrekeySig, b.RegistrationID, b.UpdatedAt)
	return err
}

func (r *E2EERepo) AddPrekeys(ctx context.Context, deviceID string, keys map[int]string) error {
	for id, pub := range keys {
		if _, err := r.db.Exec(ctx, `
			INSERT INTO one_time_prekeys (device_id, key_id, public_key)
			VALUES ($1,$2,$3)
			ON CONFLICT DO NOTHING
		`, deviceID, id, pub); err != nil {
			return err
		}
	}
	return nil
}

func (r *E2EERepo) UnusedPrekeyCount(ctx context.Context, deviceID string) (int, error) {
	var n int
	err := r.db.QueryRow(ctx, `
		SELECT COUNT(*) FROM one_time_prekeys WHERE device_id = $1 AND consumed_at IS NULL
	`, deviceID).Scan(&n)
	return n, err
}

func (r *E2EERepo) ConsumeOTK(ctx context.Context, deviceID string) (int, string, error) {
	var keyID int
	var pub string
	err := r.db.QueryRow(ctx, `
		UPDATE one_time_prekeys SET consumed_at = NOW()
		WHERE device_id = $1 AND key_id = (
			SELECT key_id FROM one_time_prekeys
			WHERE device_id = $1 AND consumed_at IS NULL
			ORDER BY key_id ASC LIMIT 1
			FOR UPDATE SKIP LOCKED
		)
		RETURNING key_id, public_key
	`, deviceID).Scan(&keyID, &pub)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, "", ErrNotFound
	}
	return keyID, pub, err
}

func (r *E2EERepo) BundlesForUser(ctx context.Context, userID string) ([]domain.DeviceKeyBundle, error) {
	rows, err := r.db.Query(ctx, `
		SELECT b.device_id, b.identity_key, b.signed_prekey_id, b.signed_prekey, b.signed_prekey_sig, b.registration_id, b.updated_at
		FROM device_key_bundles b
		JOIN devices d ON d.id = b.device_id
		WHERE d.user_id = $1 AND d.status = 'active'
		ORDER BY d.last_seen_at DESC NULLS LAST
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.DeviceKeyBundle, 0)
	for rows.Next() {
		var b domain.DeviceKeyBundle
		if err := rows.Scan(&b.DeviceID, &b.IdentityKey, &b.SignedPrekeyID, &b.SignedPrekey, &b.SignedPrekeySig, &b.RegistrationID, &b.UpdatedAt); err != nil {
			return nil, err
		}
		out = append(out, b)
	}
	return out, rows.Err()
}

// BundlesForEncrypt returns all active device bundles with a consumed OTK when available.
func (r *E2EERepo) BundlesForEncrypt(ctx context.Context, userID string) ([]domain.DeviceKeyBundle, error) {
	list, err := r.BundlesForUser(ctx, userID)
	if err != nil {
		return nil, err
	}
	for i := range list {
		if id, pub, err := r.ConsumeOTK(ctx, list[i].DeviceID); err == nil {
			list[i].OneTimePrekey = &struct {
				KeyID     int    `json:"key_id"`
				PublicKey string `json:"public_key"`
			}{KeyID: id, PublicKey: pub}
		}
	}
	return list, nil
}

func (r *E2EERepo) UserHasKeys(ctx context.Context, userID string) (bool, error) {
	var ok bool
	err := r.db.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM device_key_bundles b
			JOIN devices d ON d.id = b.device_id
			WHERE d.user_id = $1 AND d.status = 'active'
		)
	`, userID).Scan(&ok)
	return ok, err
}

func (r *E2EERepo) PeerUserIDsSharingChats(ctx context.Context, userID string) ([]string, error) {
	rows, err := r.db.Query(ctx, `
		SELECT DISTINCT cm2.user_id::text
		FROM conversation_members cm1
		JOIN conversation_members cm2 ON cm2.conversation_id = cm1.conversation_id
		WHERE cm1.user_id = $1 AND cm2.user_id <> $1
	`, userID)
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

func (r *E2EERepo) AckSafetyNumber(ctx context.Context, userID, peerUserID, fingerprint string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO safety_number_acks (user_id, peer_user_id, fingerprint, acked_at)
		VALUES ($1,$2,$3,NOW())
		ON CONFLICT (user_id, peer_user_id) DO UPDATE SET fingerprint = EXCLUDED.fingerprint, acked_at = NOW()
	`, userID, peerUserID, fingerprint)
	return err
}

func (r *E2EERepo) BundleForUser(ctx context.Context, userID string) (domain.DeviceKeyBundle, error) {
	var b domain.DeviceKeyBundle
	err := r.db.QueryRow(ctx, `
		SELECT b.device_id, b.identity_key, b.signed_prekey_id, b.signed_prekey, b.signed_prekey_sig, b.registration_id, b.updated_at
		FROM device_key_bundles b
		JOIN devices d ON d.id = b.device_id
		WHERE d.user_id = $1 AND d.status = 'active'
		ORDER BY d.last_seen_at DESC NULLS LAST
		LIMIT 1
	`, userID).Scan(&b.DeviceID, &b.IdentityKey, &b.SignedPrekeyID, &b.SignedPrekey, &b.SignedPrekeySig, &b.RegistrationID, &b.UpdatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.DeviceKeyBundle{}, ErrNotFound
	}
	if err != nil {
		return b, err
	}
	var keyID int
	var pub string
	err = r.db.QueryRow(ctx, `
		UPDATE one_time_prekeys SET consumed_at = NOW()
		WHERE device_id = $1 AND key_id = (
			SELECT key_id FROM one_time_prekeys
			WHERE device_id = $1 AND consumed_at IS NULL
			ORDER BY key_id ASC LIMIT 1
			FOR UPDATE SKIP LOCKED
		)
		RETURNING key_id, public_key
	`, b.DeviceID).Scan(&keyID, &pub)
	if err == nil {
		b.OneTimePrekey = &struct {
			KeyID     int    `json:"key_id"`
			PublicKey string `json:"public_key"`
		}{KeyID: keyID, PublicKey: pub}
	}
	return b, nil
}
