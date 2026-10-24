DROP TABLE IF EXISTS encrypted_backups;
ALTER TABLE conversations DROP COLUMN IF EXISTS e2ee_required;
