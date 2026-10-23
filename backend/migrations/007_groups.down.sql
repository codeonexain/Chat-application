DROP TABLE IF EXISTS group_join_requests;
DROP TABLE IF EXISTS group_invite_links;
ALTER TABLE conversation_members DROP CONSTRAINT IF EXISTS conversation_members_role_check;
ALTER TABLE conversations
    DROP COLUMN IF EXISTS description,
    DROP COLUMN IF EXISTS join_approval_required;
