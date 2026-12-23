-- Read-only question to the live shop database: paid revenue by country.
EXPLAIN (ANALYZE, BUFFERS)
SELECT c.country, count(*) AS paid_orders, sum(o.total_cents) AS revenue_cents
FROM orders o
JOIN customers c ON c.id = o.customer_id
WHERE o.status = 'paid'
GROUP BY c.country
ORDER BY c.country;
