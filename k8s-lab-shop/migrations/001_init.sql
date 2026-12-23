CREATE TABLE customers (
    id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       text NOT NULL,
    email      text NOT NULL UNIQUE,
    country    text NOT NULL CHECK (country IN ('AT', 'DE', 'CH', 'HU')),
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE products (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        text NOT NULL UNIQUE,
    category    text NOT NULL,
    price_cents integer NOT NULL CHECK (price_cents > 0),
    -- the shop can never sell more than it has: the database itself refuses negative stock
    stock       integer NOT NULL CHECK (stock >= 0)
);

CREATE TABLE orders (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id     bigint NOT NULL REFERENCES customers (id),
    status          text NOT NULL DEFAULT 'created' CHECK (status IN ('created', 'paid')),
    -- money is stored in cents as integers, never as floating point
    total_cents     bigint NOT NULL CHECK (total_cents >= 0),
    -- one client request = one order, even when the client retries
    idempotency_key text UNIQUE,
    created_at      timestamptz NOT NULL DEFAULT now(),
    paid_at         timestamptz,
    -- a paid order always has a payment time, an unpaid order never has one
    CHECK ((status = 'paid') = (paid_at IS NOT NULL))
);

CREATE INDEX orders_customer_created_idx ON orders (customer_id, created_at DESC);

CREATE TABLE order_items (
    order_id         bigint NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
    product_id       bigint NOT NULL REFERENCES products (id),
    quantity         integer NOT NULL CHECK (quantity > 0),
    -- price at the moment of the sale, later price changes must not rewrite history
    unit_price_cents integer NOT NULL CHECK (unit_price_cents > 0),
    PRIMARY KEY (order_id, product_id)
);

CREATE INDEX order_items_product_idx ON order_items (product_id);

-- outbox: the event is saved in the same transaction as the order, the relay sends it to Kafka later
CREATE TABLE outbox (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    event_id    uuid NOT NULL UNIQUE,
    event_type  text NOT NULL CHECK (event_type IN ('order_created', 'order_paid')),
    order_id    bigint NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
    customer_id bigint NOT NULL,
    payload     jsonb NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    sent_at     timestamptz,
    -- an order is created once and paid once
    UNIQUE (order_id, event_type)
);

-- partial index: stays small because it holds only the events that are not sent yet
CREATE INDEX outbox_unsent_idx ON outbox (id) WHERE sent_at IS NULL;
