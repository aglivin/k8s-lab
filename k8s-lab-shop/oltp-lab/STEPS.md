# Postgres by hand: what OLTP is

An OLTP database serves many short operations: one order, one payment. OLAP (Databricks, ClickHouse) computes totals over millions of rows.

All exercises run in a separate database, `lab`. They do not touch the shop data.

## 0. Setup

```bash
alias k="kubectl --context kind-k8s-lab -n shop"
k exec postgres-0 -- psql -U shop -d shop -c "CREATE DATABASE lab"
```

Open two terminals. Call them A and B. In each one, run:

```bash
kubectl --context kind-k8s-lab -n shop exec -it postgres-0 -- psql -U shop -d lab
```

You see the `lab=#` prompt. To exit: `\q`.

## 1. Transaction and rollback

A transaction means all or nothing. Transfer 500 from Anna to Ben. Anna has only 100.

Terminal A:

```sql
CREATE TABLE account (id int PRIMARY KEY, owner text, balance int CHECK (balance >= 0));
INSERT INTO account VALUES (1, 'Anna', 100), (2, 'Ben', 100);
BEGIN;
UPDATE account SET balance = balance + 500 WHERE id = 2;
UPDATE account SET balance = balance - 500 WHERE id = 1;
SELECT * FROM account;
ROLLBACK;
SELECT * FROM account ORDER BY id;
```

Expected output:

```
UPDATE 1
ERROR:  new row for relation "account" violates check constraint "account_balance_check"
DETAIL:  Failing row contains (1, Anna, -400).
ERROR:  current transaction is aborted, commands ignored until end of transaction block
ROLLBACK
 id | owner | balance
----+-------+---------
  1 | Anna  |     100
  2 | Ben   |     100
```

Ben did not get the 500, although the first `UPDATE` succeeded. This is atomicity. `CHECK` protects the data inside the database itself.

## 2. Row lock: two sessions

| Step | Terminal | Command | What you see |
|---|---|---|---|
| 1 | A | `BEGIN;` | `BEGIN` |
| 2 | A | `UPDATE account SET balance = balance - 10 WHERE id = 1;` | `UPDATE 1` |
| 3 | B | `SELECT balance FROM account WHERE id = 1;` | `100` |
| 4 | B | `UPDATE account SET balance = balance - 20 WHERE id = 1;` | nothing, B waits |
| 5 | A | the query below | `wait_event_type = Lock` |
| 6 | A | `COMMIT;` | `UPDATE 1` appears in B at once |
| 7 | B | `SELECT balance FROM account WHERE id = 1;` | `70` |

```sql
SELECT pid, wait_event_type, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = 'lab' ORDER BY pid;
```

```
 pid  | wait_event_type | state  |                       query
------+-----------------+--------+----------------------------------------------------
 1304 |                 | active | SELECT pid, wait_event_type, state, left(query, 50
 1305 | Lock            | active | UPDATE account SET balance = balance - 20 WHERE id
```

Takeaways:

- A reader does not wait for a writer. B saw the old value `100`.
- A writer waits for a writer. The lock is on one row, not on the table.

## 3. Oversell without a lock

One ticket is left. Two buyers check the stock at the same time. The application computes the new value `1 - 1` itself.

Terminal A: create the table.

```sql
CREATE TABLE ticket (id int PRIMARY KEY, stock int, sold int);
INSERT INTO ticket VALUES (1, 1, 0);
```

| Step | Terminal | Command | What you see |
|---|---|---|---|
| 1 | A and B | `BEGIN;` | `BEGIN` |
| 2 | A and B | `SELECT stock FROM ticket WHERE id = 1;` | both see `1` |
| 3 | A | `UPDATE ticket SET stock = 1 - 1, sold = sold + 1 WHERE id = 1;` | `UPDATE 1` |
| 4 | B | the same command | B waits |
| 5 | A | `COMMIT;` | `UPDATE 1` appears in B |
| 6 | B | `COMMIT;` | `COMMIT` |
| 7 | A | `SELECT * FROM ticket;` | `stock = 0, sold = 2` |

One ticket was sold to two people. There was a lock, but it came too late: B had already read the old number.

## 4. The same with FOR UPDATE

Terminal A:

```sql
UPDATE ticket SET stock = 1, sold = 0;
```

| Step | Terminal | Command | What you see |
|---|---|---|---|
| 1 | A | `BEGIN;` | `BEGIN` |
| 2 | A | `SELECT stock FROM ticket WHERE id = 1 FOR UPDATE;` | `1` |
| 3 | B | `BEGIN;` | `BEGIN` |
| 4 | B | `SELECT stock FROM ticket WHERE id = 1 FOR UPDATE;` | B waits already at the read |
| 5 | A | `UPDATE ticket SET stock = stock - 1, sold = sold + 1 WHERE id = 1;` | `UPDATE 1` |
| 6 | A | `COMMIT;` | `0` appears in B |
| 7 | B | `ROLLBACK;` | no tickets left, the order is cancelled |
| 8 | A | `SELECT * FROM ticket;` | `stock = 0, sold = 1` |

This is how `app/orders.py` works. Open the `create_order` function and find `FOR UPDATE`.

## 5. Deadlock

Two transactions take the same rows in a different order.

| Step | Terminal | Command |
|---|---|---|
| 1 | A | `BEGIN;` |
| 2 | A | `UPDATE account SET balance = balance - 1 WHERE id = 1;` |
| 3 | B | `BEGIN;` |
| 4 | B | `UPDATE account SET balance = balance - 1 WHERE id = 2;` |
| 5 | A | `UPDATE account SET balance = balance + 1 WHERE id = 2;` |
| 6 | B | `UPDATE account SET balance = balance + 1 WHERE id = 1;` |

After about a second, Postgres kills one transaction:

```
ERROR:  deadlock detected
DETAIL:  Process 1304 waits for ShareLock on transaction 10376; blocked by process 1305.
Process 1305 waits for ShareLock on transaction 10375; blocked by process 1304.
```

Run `COMMIT;` in both terminals. The losing terminal answers `ROLLBACK`.

Protection: always lock rows in the same order. Our application does `ORDER BY id FOR UPDATE`.

## 6. Index and EXPLAIN ANALYZE

Terminal A. Create 2 million rows. This takes a few seconds.

```sql
CREATE TABLE sales (id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, customer_id int, category text, amount_cents int, created_at timestamptz);
INSERT INTO sales (customer_id, category, amount_cents, created_at)
SELECT 1 + (random() * 99999)::int,
       (ARRAY['coffee','tea','equipment','sweets'])[1 + n % 4],
       100 + (random() * 5000)::int,
       now() - random() * interval '365 days'
FROM generate_series(1, 2000000) AS n;
ANALYZE sales;
EXPLAIN ANALYZE SELECT * FROM sales WHERE customer_id = 4242;
```

```
 Gather  (cost=1000.00..26686.77 rows=21 width=31) (actual time=3.121..28.190 rows=14.00 loops=1)
   Buffers: shared hit=12308 read=2960
   ->  Parallel Seq Scan on sales
         Rows Removed by Filter: 666662
 Execution Time: 28.209 ms
```

`Seq Scan` reads the whole table to find 14 rows. Three processes read 15,268 pages of 8 KB.

```sql
CREATE INDEX sales_customer_idx ON sales (customer_id);
EXPLAIN ANALYZE SELECT * FROM sales WHERE customer_id = 4242;
```

```
 Bitmap Heap Scan on sales  (actual time=0.344..0.558 rows=14.00 loops=1)
   Buffers: shared hit=10 read=7
   ->  Bitmap Index Scan on sales_customer_idx
 Execution Time: 0.572 ms
```

The query is now 50 times faster: 17 pages instead of 15,268. The cost: the index takes 15 MB and slows down every `INSERT`.

```sql
SELECT pg_size_pretty(pg_table_size('sales')), pg_size_pretty(pg_relation_size('sales_customer_idx'));
```

## 7. Why analytics is a bad idea here

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT category, date_trunc('month', created_at) AS month, sum(amount_cents) FROM sales GROUP BY 1, 2;
```

```
 HashAggregate  (actual time=1364.458..1364.659 rows=52.00 loops=1)
   Buffers: shared hit=13064 read=2204
   ->  Seq Scan on sales  (actual time=8.695..676.557 rows=2000000.00 loops=1)
 Execution Time: 1410.141 ms
```

Why this is bad:

- Postgres stores whole rows. You need 3 columns, but it reads all of them.
- An index does not help here: the query needs all rows.
- The query uses CPU and memory that the orders need.
- An order takes milliseconds, this query takes 1.4 seconds.

That is why events go through Kafka to ClickHouse. It has columnar storage for analytics.

## 8. MVCC and VACUUM

`UPDATE` in Postgres does not change a row. It writes a new version. The old one stays.

```sql
SELECT ctid, xmin, xmax, * FROM account ORDER BY id;
UPDATE account SET balance = balance + 1 WHERE id = 1;
SELECT ctid, xmin, xmax, * FROM account ORDER BY id;
```

```
 ctid  | xmin  | xmax | id | owner | balance
 (0,8) | 10376 |    0 |  1 | Anna  |      71
 ...
 (0,9) | 10382 |    0 |  1 | Anna  |      72
```

`ctid` is the address of the row. It changed: this is a new version. `xmin` is the number of the transaction that created it.

Now on the big table. Turn off autovacuum to see the dead rows.

```sql
ALTER TABLE sales SET (autovacuum_enabled = false);
SELECT pg_size_pretty(pg_table_size('sales'));
UPDATE sales SET amount_cents = amount_cents + 1;
SELECT pg_size_pretty(pg_table_size('sales'));
SELECT pg_stat_force_next_flush();
SELECT n_live_tup, n_dead_tup FROM pg_stat_user_tables WHERE relname = 'sales';
```

```
 119 MB
UPDATE 2000000
 239 MB
 n_live_tup | n_dead_tup
    2000000 |    2000000
```

```sql
VACUUM (VERBOSE) sales;
SELECT n_live_tup, n_dead_tup FROM pg_stat_user_tables WHERE relname = 'sales';
SELECT pg_size_pretty(pg_table_size('sales'));
VACUUM FULL sales;
SELECT pg_size_pretty(pg_table_size('sales'));
```

```
tuples: 2000000 removed, 2000000 remain
    2000000 |          0
 239 MB
 119 MB
```

- `VACUUM` frees space inside the file for new rows. The file does not shrink.
- `VACUUM FULL` rewrites the table and shrinks the file. It locks the table completely.
- In production, autovacuum does this. In Delta Lake, `OPTIMIZE` and `VACUUM` play a similar role.

## 9. Cleanup

Exit both terminals (`\q`). Then:

```bash
k exec postgres-0 -- psql -U shop -d shop -c "DROP DATABASE lab"
```
