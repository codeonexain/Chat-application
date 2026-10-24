DROP INDEX IF EXISTS messages_mentions_gin;

ALTER TABLE messages
    DROP COLUMN IF EXISTS mentioned_user_ids;

ALTER TABLE group_invite_links
    DROP COLUMN IF EXISTS requires_approval;
