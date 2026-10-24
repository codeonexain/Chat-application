ALTER TABLE messages DROP COLUMN IF EXISTS link_preview_id;

DROP TABLE IF EXISTS link_previews;

DROP INDEX IF EXISTS media_objects_owner_sha256_uidx;

ALTER TABLE users DROP COLUMN IF EXISTS media_bytes_used;
