-- Revenue by category and revenue by order are the same money, counted in two ways.
with mart as (
    select sum(revenue_cents) as cents
    from {{ ref('mart_daily_revenue') }}
),

orders as (
    select sum(revenue_cents) as cents
    from {{ ref('fct_orders') }}
)

select
    mart.cents as mart_cents,
    orders.cents as orders_cents
from mart
cross join orders
where mart.cents != orders.cents
