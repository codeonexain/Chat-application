ALTER TABLE messages DROP CONSTRAINT IF EXISTS messages_type_check;
ALTER TABLE messages DROP COLUMN IF EXISTS media_id, DROP COLUMN IF EXISTS message_type;
DROP TABLE IF EXISTS media_objects;
