-- Analytics question: paid revenue by country and category. Reads all rows, but only 4 of 15 columns.
SELECT country, category, count(*) AS paid_orders, sum(total_cents) AS revenue_cents
FROM orders_5m
WHERE is_paid = 1
GROUP BY country, category
ORDER BY country, category
