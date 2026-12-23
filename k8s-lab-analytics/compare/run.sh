#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
KUBECTL="kubectl --context kind-k8s-lab -n analytics"

pg() {
  $KUBECTL exec -i compare-postgres -- sh -c 'exec psql -qAt -U "$POSTGRES_USER" -d compare'
}

ch() {
  ../clickhouse/ch.sh "$@"
}

load() {
  $KUBECTL apply -f postgres.yaml
  $KUBECTL wait --for=condition=Ready pod/compare-postgres --timeout=180s
  ch < 01_create.sql
  if [ "$(echo "SELECT to_regclass('orders_5m') IS NULL" | pg)" = "t" ]; then
    pg < 02_postgres_table.sql
    $KUBECTL exec clickhouse-0 -- sh -c 'clickhouse-client --user "$CLICKHOUSE_USER" --password "$CLICKHOUSE_PASSWORD" --query "
      INSERT INTO FUNCTION postgresql('"'compare-postgres:5432', 'compare', 'orders_5m'"', '"'"'$CLICKHOUSE_USER'"'"', '"'"'$CLICKHOUSE_PASSWORD'"'"')
      SELECT * FROM compare.orders_5m"'
    echo "ALTER TABLE orders_5m ADD PRIMARY KEY (order_id); VACUUM ANALYZE orders_5m;" | pg
  fi
}

measure_clickhouse() {
  local id="compare-$1-$RANDOM$RANDOM"
  for run in 1 2 3; do
    ch --query_id "$id-$run" --use_query_condition_cache 0 --query "$(sed 's/orders_5m/compare.orders_5m/' "$2")" >/dev/null
  done
  ch --query "SYSTEM FLUSH LOGS query_log"
  ch --query "SELECT '$1', 'clickhouse', query_duration_ms, read_rows, formatReadableSize(read_bytes)
    FROM system.query_log WHERE query_id = '$id-3' AND type = 'QueryFinish'"
}

measure_postgres() {
  for run in 1 2 3; do
    { echo "EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)"; cat "$2"; echo ";"; } | pg > "$plan"
  done
  python3 plan_summary.py "$1" < "$plan"
}

plan=$(mktemp)
load
{
  printf 'question\tengine\ttime_ms\trows_read\tbytes_read\n'
  for question in 03_one_key 04_two_keys 05_lookup; do
    measure_postgres "$question" "$question.sql"
    measure_clickhouse "$question" "$question.sql"
  done
} | column -t -s "$(printf '\t')"

echo
echo "size on disk: postgres $(echo "SELECT pg_size_pretty(pg_total_relation_size('orders_5m'))" | pg), clickhouse $(ch --query "SELECT formatReadableSize(sum(bytes_on_disk)) FROM system.parts WHERE active AND database = 'compare'")"
echo "same answer: postgres $(cat 04_two_keys.sql | pg | tr '|' '\t' | cksum), clickhouse $(ch --query "$(sed 's/orders_5m/compare.orders_5m/' 04_two_keys.sql)" | cksum)"
