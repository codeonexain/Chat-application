DROP TABLE IF EXISTS poll_votes;
DROP TABLE IF EXISTS poll_options;
DROP TABLE IF EXISTS polls;
ALTER TABLE messages DROP COLUMN IF EXISTS expires_at, DROP COLUMN IF EXISTS view_once;
ALTER TABLE conversations DROP COLUMN IF EXISTS disappearing_seconds;
DROP TABLE IF EXISTS call_sessions;
DROP TABLE IF EXISTS status_views;
DROP TABLE IF EXISTS status_posts;
