-- 5 million synthetic orders. Same rules as in the shop: country, category, amount in cents.
-- 15 columns on purpose: real tables are wide, analytics reads only a few columns.
CREATE DATABASE IF NOT EXISTS compare;

DROP TABLE IF EXISTS compare.orders_5m;

CREATE TABLE compare.orders_5m
(
    order_id UInt64,
    customer_id UInt32,
    country LowCardinality(String),
    category LowCardinality(String),
    is_paid UInt8,
    total_cents UInt32,
    quantity UInt8,
    created_at DateTime('UTC'),
    channel LowCardinality(String),
    device LowCardinality(String),
    campaign LowCardinality(String),
    street String,
    city String,
    email String,
    note String
)
ENGINE = MergeTree
ORDER BY (created_at, order_id);

INSERT INTO compare.orders_5m
SELECT
    number + 1 AS order_id,
    cityHash64(number, 'customer') % 200000 + 1 AS customer_id,
    ['AT', 'DE', 'CH', 'HU'][cityHash64(number, 'country') % 4 + 1] AS country,
    ['coffee', 'tea', 'equipment', 'sweets'][cityHash64(number, 'category') % 4 + 1] AS category,
    cityHash64(number, 'paid') % 10 < 8 AS is_paid,
    cityHash64(number, 'total') % 20000 + 300 AS total_cents,
    cityHash64(number, 'quantity') % 5 + 1 AS quantity,
    toDateTime('2026-01-01 00:00:00', 'UTC') + cityHash64(number, 'time') % 30000000 AS created_at,
    ['web', 'app', 'partner'][cityHash64(number, 'channel') % 3 + 1] AS channel,
    ['phone', 'laptop', 'tablet'][cityHash64(number, 'device') % 3 + 1] AS device,
    concat('campaign-', toString(cityHash64(number, 'campaign') % 50)) AS campaign,
    concat('Street ', toString(cityHash64(number, 'street') % 100000)) AS street,
    concat('City ', toString(cityHash64(number, 'city') % 2000)) AS city,
    concat('customer', toString(customer_id), '@example.com') AS email,
    lower(hex(sipHash128(number))) AS note
FROM numbers(5000000);

OPTIMIZE TABLE compare.orders_5m FINAL;
