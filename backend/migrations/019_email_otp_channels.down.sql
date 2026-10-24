DROP TABLE IF EXISTS channel_posts;
DROP TABLE IF EXISTS channel_followers;
DROP TABLE IF EXISTS channels;
DROP TABLE IF EXISTS email_otps;
ALTER TABLE users DROP COLUMN IF EXISTS email_verified_at;
