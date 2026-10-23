DROP INDEX IF EXISTS idx_messages_conversation_body_trgm;
DROP INDEX IF EXISTS idx_message_stars_user_created;
DROP TABLE IF EXISTS message_stars;
ALTER TABLE messages DROP COLUMN IF EXISTS forwarded_from_id;
ALTER TABLE users DROP COLUMN IF EXISTS last_seen_at;
