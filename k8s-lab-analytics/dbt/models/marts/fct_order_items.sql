{{ config(order_by='(order_id, product_id)') }}

-- One row per order and product.
-- Payment status comes from fct_orders, so both fact tables describe the same moment.
select
    items.order_id as order_id,
    items.product_id as product_id,
    items.product_name as product_name,
    items.category as category,
    orders.country as country,
    orders.paid_at as paid_at,
    orders.is_paid as is_paid,
    items.quantity as quantity,
    items.quantity * items.unit_price_cents as amount_cents,
    if(orders.is_paid, amount_cents, 0) as revenue_cents
from {{ ref('stg_order_items') }} as items
inner join {{ ref('fct_orders') }} as orders on items.order_id = orders.order_id
