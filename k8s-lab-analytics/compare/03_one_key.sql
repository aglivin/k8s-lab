-- Analytics question: paid revenue by country. Reads all rows, but only 3 of 15 columns.
SELECT country, count(*) AS paid_orders, sum(total_cents) AS revenue_cents
FROM orders_5m
WHERE is_paid = 1
GROUP BY country
ORDER BY country
