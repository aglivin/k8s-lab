{{ config(order_by='(revenue_date, country, category)') }}

-- Revenue belongs to the day of payment (UTC), not to the day of the order.
select
    toDate(assumeNotNull(paid_at)) as revenue_date,
    country,
    category,
    uniqExact(order_id) as paid_orders,
    sum(quantity) as items_sold,
    sum(revenue_cents) as revenue_cents,
    toDecimal64(revenue_cents, 2) / 100 as revenue_eur
from {{ ref('fct_order_items') }}
where is_paid
group by revenue_date, country, category
