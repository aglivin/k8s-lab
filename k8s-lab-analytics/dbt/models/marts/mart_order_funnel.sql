{{ config(order_by='(created_date, country)') }}

-- Funnel: how many created orders were paid, and how long the payment took.
select
    toDate(created_at) as created_date,
    country,
    count() as created_orders,
    countIf(is_paid) as paid_orders,
    round(paid_orders / created_orders, 4) as paid_rate,
    round(ifNull(avgIf(dateDiff('millisecond', created_at, paid_at), is_paid), 0) / 1000, 2) as avg_seconds_to_pay
from {{ ref('fct_orders') }}
group by created_date, country
