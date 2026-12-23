-- The same table in a row store. The primary key is an index on order_id.
CREATE TABLE orders_5m (
    order_id bigint,
    customer_id integer,
    country text,
    category text,
    is_paid smallint,
    total_cents integer,
    quantity smallint,
    created_at timestamp,
    channel text,
    device text,
    campaign text,
    street text,
    city text,
    email text,
    note text
);
