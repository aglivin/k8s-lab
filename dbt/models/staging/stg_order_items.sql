-- Both events of an order carry the same list of items.
-- We take the list from one event only, otherwise every item would count twice.
with one_event_per_order as (
    select
        order_id,
        items
    from {{ ref('stg_order_events') }}
    order by order_id, event_type
    limit 1 by order_id
)

-- ARRAY JOIN turns one row with a list into one row per item, like explode() in Databricks.
select
    order_id,
    item.product_id as product_id,
    item.product_name as product_name,
    item.category as category,
    item.quantity as quantity,
    item.unit_price_cents as unit_price_cents
from one_event_per_order
array join items as item
