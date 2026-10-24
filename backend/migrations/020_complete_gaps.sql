-- Image stickers + optional image_url on stickers.

ALTER TABLE stickers
    ADD COLUMN IF NOT EXISTS image_url TEXT NOT NULL DEFAULT '';

INSERT INTO sticker_packs (id, name, publisher)
VALUES ('relay-faces', 'Relay Faces', 'Relay')
ON CONFLICT (id) DO NOTHING;

INSERT INTO stickers (id, pack_id, emoji, sort_order, image_url) VALUES
    ('relay-faces-1', 'relay-faces', '😊', 1, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f60a.png'),
    ('relay-faces-2', 'relay-faces', '😂', 2, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f602.png'),
    ('relay-faces-3', 'relay-faces', '🔥', 3, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f525.png'),
    ('relay-faces-4', 'relay-faces', '❤️', 4, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/2764.png'),
    ('relay-faces-5', 'relay-faces', '👍', 5, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f44d.png'),
    ('relay-faces-6', 'relay-faces', '🎉', 6, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f389.png'),
    ('relay-faces-7', 'relay-faces', '😎', 7, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f60e.png'),
    ('relay-faces-8', 'relay-faces', '🙏', 8, 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f64f.png')
ON CONFLICT (id) DO UPDATE SET image_url = EXCLUDED.image_url;
