-- Step 1. The final home of every order event.
-- Kafka can deliver one event twice. Both copies have the same sorting key,
-- so ReplacingMergeTree keeps only one of them.
-- The cleanup runs later, in the background. Read with FINAL to see clean data now.
CREATE TABLE IF NOT EXISTS raw_order_events
(
    event_id UUID,
    event_type LowCardinality(String),
    occurred_at DateTime64(3, 'UTC'),
    order_id UInt64,
    customer_id UInt64,
    country LowCardinality(String),
    status LowCardinality(String),
    total_cents UInt64,
    items Array(Tuple(
        product_id UInt64,
        product_name String,
        category String,
        quantity UInt32,
        unit_price_cents UInt64
    )),
    kafka_partition UInt64,
    kafka_offset UInt64,
    ingested_at DateTime64(3, 'UTC') DEFAULT now64(3)
)
ENGINE = ReplacingMergeTree(ingested_at)
ORDER BY (order_id, event_type, event_id);

-- Step 2. The place for messages that we cannot use.
-- A bad message lands here with the reason. It never stops the good ones.
CREATE TABLE IF NOT EXISTS rejected_order_events
(
    kafka_topic LowCardinality(String),
    kafka_partition UInt64,
    kafka_offset UInt64,
    raw_message String,
    reason String,
    ingested_at DateTime64(3, 'UTC') DEFAULT now64(3)
)
ENGINE = MergeTree
ORDER BY (kafka_topic, kafka_partition, kafka_offset);

-- Step 3. The Kafka consumer. This table stores nothing.
-- Every message is read once by the consumer group clickhouse-shop-orders.
CREATE TABLE IF NOT EXISTS orders_queue
(
    event_id UUID,
    event_type String,
    occurred_at DateTime64(3, 'UTC'),
    order_id UInt64,
    customer_id UInt64,
    country String,
    status String,
    total_cents UInt64,
    items Array(Tuple(
        product_id UInt64,
        product_name String,
        category String,
        quantity UInt32,
        unit_price_cents UInt64
    ))
)
ENGINE = Kafka
SETTINGS
    kafka_broker_list = 'kafka.streaming.svc.cluster.local:9092',
    kafka_topic_list = 'shop.orders.v1',
    kafka_group_name = 'clickhouse-shop-orders',
    kafka_format = 'JSONEachRow',
    kafka_handle_error_mode = 'stream',
    kafka_flush_interval_ms = 2000,
    date_time_input_format = 'best_effort';

-- Reading starts with the first view. Stop it until both views exist,
-- otherwise a bad message can pass before the second view is ready.
SYSTEM STOP orders_queue;

-- Step 4. A materialized view here is a trigger: new messages go in, rows go out.
-- Good messages: correct JSON, a real order, a known event type.
CREATE MATERIALIZED VIEW IF NOT EXISTS orders_queue_to_raw TO raw_order_events AS
SELECT
    event_id,
    event_type,
    occurred_at,
    order_id,
    customer_id,
    country,
    status,
    total_cents,
    items,
    _partition AS kafka_partition,
    _offset AS kafka_offset
FROM orders_queue
WHERE _error = '' AND order_id > 0 AND event_type IN ('order_created', 'order_paid');

-- Everything else goes to the rejected table.
CREATE MATERIALIZED VIEW IF NOT EXISTS orders_queue_to_rejected TO rejected_order_events AS
SELECT
    _topic AS kafka_topic,
    _partition AS kafka_partition,
    _offset AS kafka_offset,
    _raw_message AS raw_message,
    if(_error != '', _error, 'order_id is missing or event_type is unknown') AS reason
FROM orders_queue
WHERE _error != '' OR order_id = 0 OR event_type NOT IN ('order_created', 'order_paid');

SYSTEM START orders_queue;
