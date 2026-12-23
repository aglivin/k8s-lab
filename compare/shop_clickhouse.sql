-- The same question to the analytics copy. The numbers must match when the lag is 0.
SELECT country, count() AS paid_orders, sum(total_cents) AS revenue_cents
FROM raw_order_events FINAL
WHERE event_type = 'order_paid'
GROUP BY country
ORDER BY country
