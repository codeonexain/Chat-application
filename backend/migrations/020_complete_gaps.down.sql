DELETE FROM stickers WHERE pack_id = 'relay-faces';
DELETE FROM sticker_packs WHERE id = 'relay-faces';
ALTER TABLE stickers DROP COLUMN IF EXISTS image_url;
