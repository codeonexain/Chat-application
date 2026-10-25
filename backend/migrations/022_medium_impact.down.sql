DROP TABLE IF EXISTS chat_exports;
DROP TABLE IF EXISTS user_stickers;
DROP TABLE IF EXISTS call_link_joins;
DROP TABLE IF EXISTS missed_call_notes;
DROP TABLE IF EXISTS conversation_calendar_event_rsvps;
DROP TABLE IF EXISTS conversation_calendar_events;
DROP TABLE IF EXISTS broadcast_list_members;
DROP TABLE IF EXISTS broadcast_lists;
DROP TABLE IF EXISTS conversation_themes;
DROP TABLE IF EXISTS message_edit_history;

ALTER TABLE messages DROP CONSTRAINT IF EXISTS messages_message_type_check;
ALTER TABLE messages
    ADD CONSTRAINT messages_message_type_check
    CHECK (message_type IN ('text', 'media', 'voice', 'system'));
