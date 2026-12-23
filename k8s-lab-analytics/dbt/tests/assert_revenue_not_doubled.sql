-- The raw table can hold copies of an event. We count each paid order once by hand
-- and compare with fct_orders. The test fails when a duplicate changes revenue.
with expected as (
    select sum(total_cents) as cents
    from (
        select
            order_id,
            any(total_cents) as total_cents
        from {{ source('shop', 'raw_order_events') }}
        where event_type = 'order_paid'
        group by order_id
    )
    where order_id in (select order_id from {{ ref('fct_orders') }} where is_paid)
),

actual as (
    select sum(revenue_cents) as cents
    from {{ ref('fct_orders') }}
)

select
    expected.cents as expected_cents,
    actual.cents as actual_cents
from expected
cross join actual
where expected.cents != actual.cents
