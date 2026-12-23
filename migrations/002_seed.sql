INSERT INTO products (name, category, price_cents, stock)
SELECT name, category, price_cents, 10000000
FROM (VALUES
    ('Espresso Beans 1kg', 'coffee', 1890),
    ('Filter Coffee 500g', 'coffee', 990),
    ('Decaf Beans 500g', 'coffee', 1090),
    ('Cold Brew Pack', 'coffee', 750),
    ('Capsules 50', 'coffee', 1650),
    ('Green Tea 100g', 'tea', 690),
    ('Black Tea 100g', 'tea', 620),
    ('Mint Tea 20 bags', 'tea', 340),
    ('Chai Blend 200g', 'tea', 880),
    ('Matcha 50g', 'tea', 1590),
    ('French Press', 'equipment', 2990),
    ('Burr Grinder', 'equipment', 8900),
    ('Moka Pot', 'equipment', 3450),
    ('Kettle', 'equipment', 4990),
    ('Scale', 'equipment', 2490),
    ('Dark Chocolate', 'sweets', 390),
    ('Almond Biscotti', 'sweets', 540),
    ('Honey 250g', 'sweets', 720),
    ('Cane Sugar 1kg', 'sweets', 310),
    ('Hazelnut Spread', 'sweets', 610)
) AS seed (name, category, price_cents);

INSERT INTO customers (name, email, country)
SELECT 'Customer ' || n,
       'customer' || n || '@example.com',
       (ARRAY['AT', 'DE', 'CH', 'HU'])[1 + n % 4]
FROM generate_series(1, 1000) AS n;
