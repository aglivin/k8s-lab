-- FINAL merges the copies of an event at read time.
-- Kafka may deliver an event twice, revenue must count it once.
select
    event_id,
    event_type,
    occurred_at,
    order_id,
    customer_id,
    country,
    total_cents,
    items
from {{ source('shop', 'raw_order_events') }} final
