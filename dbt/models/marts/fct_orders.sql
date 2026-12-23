{{ config(order_by='order_id') }}

-- One row per order. Two events (created, paid) become two time columns.
-- Business rule: revenue exists only after payment. An unpaid order has revenue 0.
select
    order_id,
    any(customer_id) as customer_id,
    any(country) as country,
    minIf(occurred_at, event_type = 'order_created') as created_at,
    if(is_paid, minIf(occurred_at, event_type = 'order_paid'), null) as paid_at,
    countIf(event_type = 'order_paid') > 0 as is_paid,
    any(total_cents) as total_cents,
    if(is_paid, total_cents, 0) as revenue_cents
from {{ ref('stg_order_events') }}
group by order_id
