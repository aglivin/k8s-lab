# Postgres and ClickHouse: one question, two databases

Postgres stores whole rows: it is a row store. ClickHouse stores each column separately: it is a column store.

## 1. Live shop data

This query only reads the shop database:

```bash
kubectl --context kind-k8s-lab -n shop exec -i postgres-0 -- \
  sh -c 'PGOPTIONS="-c default_transaction_read_only=on" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < compare/shop_postgres.sql
clickhouse/ch.sh < compare/shop_clickhouse.sql
```

The first command prints the query plan. Delete the `EXPLAIN` line in the file, and you see the answer itself. The answers are equal:

| country | Paid | Revenue, cents |
|---|---|---|
| AT | 1000 | 6988990 |
| CH | 1034 | 7483000 |
| DE | 989 | 6967190 |
| HU | 977 | 7076000 |

Postgres answered in 2 ms. With 5000 orders there is no difference: you do not need a separate analytics database here.

## 2. Five million rows

```bash
make compare
```

The script does three things:

1. It creates 5 million rows in ClickHouse, table `compare.orders_5m`.
2. It copies them into a separate temporary pod, `compare-postgres`. It does not touch the shop database.
3. It runs each query three times and shows the third run.

```
question     engine      time_ms  rows_read  bytes_read
03_one_key   postgres    558.75   4999999    861.69 MiB
03_one_key   clickhouse  84       5000000    28.61 MiB
04_two_keys  postgres    521.86   4999999    861.69 MiB
04_two_keys  clickhouse  328      5000000    33.38 MiB
05_lookup    postgres    0.07     1          56.00 KiB
05_lookup    clickhouse  52       5000000    38.46 MiB

size on disk: postgres 969 MB, clickhouse 343.50 MiB
```

## 3. How to read this

**Sum by country (`03_one_key`).** Both databases read all rows. Postgres read 862 MiB: all 15 columns. ClickHouse read 29 MiB: only 3 columns. It answered 6.7 times faster.

**Sum by country and category (`04_two_keys`).** ClickHouse reads almost as much, but answers only 1.6 times faster. The time goes into grouping by two text keys, not into reading.

**One order (`05_lookup`).** Postgres found the row through an index in 0.07 ms. ClickHouse read the whole `order_id` column and spent 52 ms. The table is sorted by `created_at`, so a fast search by `order_id` is not possible.

| Question | Database | Why |
|---|---|---|
| Show one order | Postgres | the index leads straight to the row |
| Change the status of an order | Postgres | a transaction changes one row |
| Calculate revenue for a year | ClickHouse | it reads only the needed columns |

That is why the shop writes to Postgres, and analytics reads from ClickHouse. Kafka connects them.

## 4. Measurement conditions

- Times are approximate. A repeat gives different numbers, but the ranking stays.
- ClickHouse uses 2 threads. Postgres uses 3 processes.
- `rows_read` for Postgres is 1 lower: the plan rounds the average across processes.
- `bytes_read` for ClickHouse is the size after decompression. For Postgres it is 8 KiB pages, from memory and from disk.
- I turned off `use_query_condition_cache` for ClickHouse. Otherwise a repeated query skips blocks, and the comparison is unfair.

## 5. Clean up

```bash
make compare-clean
```
