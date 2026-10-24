DROP TABLE IF EXISTS push_jobs;

ALTER TABLE privacy_settings
    DROP CONSTRAINT IF EXISTS privacy_quiet_start_check;
ALTER TABLE privacy_settings
    DROP CONSTRAINT IF EXISTS privacy_quiet_end_check;

ALTER TABLE privacy_settings
    DROP COLUMN IF EXISTS quiet_hours_enabled,
    DROP COLUMN IF EXISTS quiet_hours_start,
    DROP COLUMN IF EXISTS quiet_hours_end;
