DROP TABLE IF EXISTS abuse_reports;
DROP TABLE IF EXISTS push_delivery_log;
ALTER TABLE messages DROP COLUMN IF EXISTS envelope;
