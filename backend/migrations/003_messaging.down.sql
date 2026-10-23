DROP TABLE IF EXISTS device_sync_cursors;
DROP TABLE IF EXISTS contacts;
DROP TABLE IF EXISTS conversation_events;
DROP TABLE IF EXISTS message_reactions;
DROP TABLE IF EXISTS message_delivery;
DROP TABLE IF EXISTS direct_pairs;

DROP INDEX IF EXISTS idx_messages_client_idempotency;
DROP INDEX IF EXISTS idx_messages_conversation_seq;
DROP INDEX IF EXISTS idx_messages_conversation_created_v2;
DROP INDEX IF EXISTS idx_users_email_hash;

ALTER TABLE messages
    DROP COLUMN IF EXISTS sender_device_id,
    DROP COLUMN IF EXISTS client_message_id,
    DROP COLUMN IF EXISTS seq,
    DROP COLUMN IF EXISTS reply_to_id,
    DROP COLUMN IF EXISTS edited_at,
    DROP COLUMN IF EXISTS deleted_for_everyone_at,
    DROP COLUMN IF EXISTS deleted_body_placeholder;

ALTER TABLE conversation_members
    DROP COLUMN IF EXISTS role,
    DROP COLUMN IF EXISTS left_at,
    DROP COLUMN IF EXISTS last_read_seq;

ALTER TABLE conversations
    DROP CONSTRAINT IF EXISTS conversations_type_check,
    DROP COLUMN IF EXISTS type,
    DROP COLUMN IF EXISTS next_seq,
    DROP COLUMN IF EXISTS created_by,
    DROP COLUMN IF EXISTS updated_at;

ALTER TABLE users DROP COLUMN IF EXISTS email_hash;
