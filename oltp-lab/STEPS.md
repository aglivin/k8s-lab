# Postgres руками: что такое OLTP

OLTP база обслуживает много коротких операций: один заказ, одна оплата. OLAP (Databricks, ClickHouse) считает итоги по миллионам строк.

Все упражнения идут в отдельной базе `lab`. Данные магазина они не трогают.

## 0. Подготовка

```bash
alias k="kubectl --context kind-k8s-lab -n shop"
k exec postgres-0 -- psql -U shop -d shop -c "CREATE DATABASE lab"
```

Открой два терминала. Назови их A и B. В каждом запусти:

```bash
kubectl --context kind-k8s-lab -n shop exec -it postgres-0 -- psql -U shop -d lab
```

Ты увидишь приглашение `lab=#`. Выход: `\q`.

## 1. Transaction и rollback

Transaction значит: либо всё, либо ничего. Переводим 500 от Anna к Ben. У Anna только 100.

Терминал A:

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

Ожидаемый вывод:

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

Ben не получил 500, хотя первый `UPDATE` прошёл. Это atomicity. `CHECK` защищает данные внутри самой базы.

## 2. Row lock: две сессии

| Шаг | Терминал | Команда | Что видишь |
|---|---|---|---|
| 1 | A | `BEGIN;` | `BEGIN` |
| 2 | A | `UPDATE account SET balance = balance - 10 WHERE id = 1;` | `UPDATE 1` |
| 3 | B | `SELECT balance FROM account WHERE id = 1;` | `100` |
| 4 | B | `UPDATE account SET balance = balance - 20 WHERE id = 1;` | ничего, B ждёт |
| 5 | A | запрос ниже | `wait_event_type = Lock` |
| 6 | A | `COMMIT;` | в B сразу появляется `UPDATE 1` |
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

Выводы:

- Читатель не ждёт писателя. B видел старое значение `100`.
- Писатель ждёт писателя. Lock стоит на одной строке, не на таблице.

## 3. Oversell без lock

Остался один билет. Два покупателя одновременно проверяют stock. Приложение само считает новое значение `1 - 1`.

Терминал A: создай таблицу.

```sql
CREATE TABLE ticket (id int PRIMARY KEY, stock int, sold int);
INSERT INTO ticket VALUES (1, 1, 0);
```

| Шаг | Терминал | Команда | Что видишь |
|---|---|---|---|
| 1 | A и B | `BEGIN;` | `BEGIN` |
| 2 | A и B | `SELECT stock FROM ticket WHERE id = 1;` | оба видят `1` |
| 3 | A | `UPDATE ticket SET stock = 1 - 1, sold = sold + 1 WHERE id = 1;` | `UPDATE 1` |
| 4 | B | та же команда | B ждёт |
| 5 | A | `COMMIT;` | в B появляется `UPDATE 1` |
| 6 | B | `COMMIT;` | `COMMIT` |
| 7 | A | `SELECT * FROM ticket;` | `stock = 0, sold = 2` |

Один билет продан двум людям. Lock был, но слишком поздно: B уже прочитал старое число.

## 4. То же самое с FOR UPDATE

Терминал A:

```sql
UPDATE ticket SET stock = 1, sold = 0;
```

| Шаг | Терминал | Команда | Что видишь |
|---|---|---|---|
| 1 | A | `BEGIN;` | `BEGIN` |
| 2 | A | `SELECT stock FROM ticket WHERE id = 1 FOR UPDATE;` | `1` |
| 3 | B | `BEGIN;` | `BEGIN` |
| 4 | B | `SELECT stock FROM ticket WHERE id = 1 FOR UPDATE;` | B ждёт уже на чтении |
| 5 | A | `UPDATE ticket SET stock = stock - 1, sold = sold + 1 WHERE id = 1;` | `UPDATE 1` |
| 6 | A | `COMMIT;` | в B появляется `0` |
| 7 | B | `ROLLBACK;` | билетов нет, заказ отменён |
| 8 | A | `SELECT * FROM ticket;` | `stock = 0, sold = 1` |

Именно так работает `app/orders.py`. Открой функцию `create_order` и найди `FOR UPDATE`.

## 5. Deadlock

Две транзакции берут те же строки в разном порядке.

| Шаг | Терминал | Команда |
|---|---|---|
| 1 | A | `BEGIN;` |
| 2 | A | `UPDATE account SET balance = balance - 1 WHERE id = 1;` |
| 3 | B | `BEGIN;` |
| 4 | B | `UPDATE account SET balance = balance - 1 WHERE id = 2;` |
| 5 | A | `UPDATE account SET balance = balance + 1 WHERE id = 2;` |
| 6 | B | `UPDATE account SET balance = balance + 1 WHERE id = 1;` |

Примерно через секунду Postgres убивает одну транзакцию:

```
ERROR:  deadlock detected
DETAIL:  Process 1304 waits for ShareLock on transaction 10376; blocked by process 1305.
Process 1305 waits for ShareLock on transaction 10375; blocked by process 1304.
```

Сделай `COMMIT;` в обоих терминалах. У проигравшего терминала ответ будет `ROLLBACK`.

Защита: всегда блокируй строки в одном порядке. Наше приложение делает `ORDER BY id FOR UPDATE`.

## 6. Index и EXPLAIN ANALYZE

Терминал A. Создаём 2 миллиона строк, это несколько секунд.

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

`Seq Scan` читает всю таблицу ради 14 строк. Три процесса читают 15 268 страниц по 8 KB.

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

Стало в 50 раз быстрее: 17 страниц вместо 15 268. Цена: index занимает 15 MB и замедляет каждый `INSERT`.

```sql
SELECT pg_size_pretty(pg_table_size('sales')), pg_size_pretty(pg_relation_size('sales_customer_idx'));
```

## 7. Почему аналитика здесь плохая идея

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

Почему это плохо:

- Postgres хранит строки целиком. Нужны 3 колонки, а читаются все.
- Index тут не помогает: нужны все строки.
- Запрос занимает CPU и память, которые нужны заказам.
- Заказ длится миллисекунды, этот запрос идёт 1,4 секунды.

Поэтому события уходят через Kafka в ClickHouse. Там колонки и аналитика.

## 8. MVCC и VACUUM

`UPDATE` в Postgres не меняет строку. Он пишет новую версию. Старая остаётся.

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

`ctid` это адрес строки. Он изменился: это новая версия. `xmin` это номер транзакции, которая её создала.

Теперь на большой таблице. Отключаем autovacuum, чтобы увидеть мусор.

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

- `VACUUM` освобождает место внутри файла для новых строк. Файл не уменьшается.
- `VACUUM FULL` переписывает таблицу и уменьшает файл. Он блокирует таблицу полностью.
- В production работает autovacuum. В Delta Lake похожую роль играют `OPTIMIZE` и `VACUUM`.

## 9. Уборка

Выйди из обоих терминалов (`\q`). Потом:

```bash
k exec postgres-0 -- psql -U shop -d shop -c "DROP DATABASE lab"
```
