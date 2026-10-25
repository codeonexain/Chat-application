ALTER TABLE missed_call_notes
    DROP COLUMN IF EXISTS duration_ms,
    DROP COLUMN IF EXISTS transcript;

DROP TABLE IF EXISTS sticker_maker_items;
DROP TABLE IF EXISTS view_once_opens;
DROP TABLE IF EXISTS conversation_highlights;
DROP TABLE IF EXISTS transfer_packages;

ALTER TABLE conversation_themes
    DROP COLUMN IF EXISTS bubble_mine,
    DROP COLUMN IF EXISTS bubble_theirs,
    DROP COLUMN IF EXISTS accent,
    DROP COLUMN IF EXISTS pattern;

DROP TABLE IF EXISTS theme_presets;
DROP TABLE IF EXISTS conversation_privacy;
