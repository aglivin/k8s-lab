#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

postgres() {
  kubectl --context kind-k8s-lab -n shop exec postgres-0 -- sh -c \
    'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "select count(*), count(*) filter (where status = '"'paid'"'), coalesce(sum(total_cents) filter (where status = '"'paid'"'), 0) from orders"'
}

clickhouse() {
  "$ROOT/k8s-lab-analytics/clickhouse/ch.sh" --format TSV --query "$1" | tr '\t' ' '
}

shop="$(postgres)"
facts="$(clickhouse 'SELECT count(), countIf(is_paid), sum(revenue_cents) FROM marts.fct_orders')"
mart="$(clickhouse 'SELECT sum(revenue_cents) FROM marts.mart_daily_revenue')"

echo "source       orders paid cents"
echo "postgres     $shop"
echo "fct_orders   $facts"
echo "mart revenue $mart"

if [[ "$shop" != "$facts" || "${shop##* }" != "$mart" ]]; then
  echo "MISMATCH"
  exit 1
fi
if [[ "${shop%% *}" == 0 ]]; then
  echo "NO ORDERS: run the load first"
  exit 1
fi
echo "OK"
