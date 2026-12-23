#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
KUBECTL="kubectl --context kind-k8s-lab -n analytics"
TOPIC=analytics-ingest-test
KAFKA=kafka.streaming.svc.cluster.local:9092

kafka() {
  $KUBECTL exec -i kafka-tool -- "/opt/kafka/bin/$1" --bootstrap-server "$KAFKA" "${@:2}"
}

cleanup() {
  ./ch.sh --query "DROP DATABASE IF EXISTS ingest_test SYNC" || true
  kafka kafka-topics.sh --delete --topic "$TOPIC" || true
  for _ in $(seq 10); do
    kafka kafka-consumer-groups.sh --delete --group ingest-test >/dev/null 2>&1 && break
    sleep 2
  done
  $KUBECTL delete pod kafka-tool --ignore-not-found --grace-period=1
}
trap cleanup EXIT

expect() {
  if [ "$2" = "$3" ]; then echo "OK    $1: $2"; else echo "FAIL  $1: got $2, expected $3"; exit 1; fi
}

$KUBECTL run kafka-tool --image=apache/kafka:4.3.2 --restart=Never \
  --overrides='{"spec":{"containers":[{"name":"kafka-tool","image":"apache/kafka:4.3.2","command":["sleep","600"],"resources":{"requests":{"cpu":"100m","memory":"256Mi"},"limits":{"memory":"768Mi"}}}]}}'
$KUBECTL wait --for=condition=Ready pod/kafka-tool --timeout=120s
kafka kafka-topics.sh --create --topic "$TOPIC" --partitions 3 --replication-factor 1

./ch.sh --query "CREATE DATABASE ingest_test"
{ echo "USE ingest_test;"; sed -e "s/shop\.orders\.v1/$TOPIC/" -e "s/clickhouse-shop-orders/ingest-test/" sql/01_ingest.sql; } | ./ch.sh

kafka kafka-console-producer.sh --topic "$TOPIC" < tests/events.jsonl
for _ in $(seq 30); do
  seen=$(./ch.sh --query "SELECT (SELECT count() FROM ingest_test.raw_order_events) + (SELECT count() FROM ingest_test.rejected_order_events)")
  [ "$seen" -ge 7 ] && break
  sleep 1
done

expect "unique good events" "$(./ch.sh --query "SELECT count() FROM ingest_test.raw_order_events FINAL")" 3
expect "paid cents, duplicate not counted" "$(./ch.sh --query "SELECT sum(total_cents) FROM ingest_test.raw_order_events FINAL WHERE event_type = 'order_paid'")" 4470
expect "rejected messages" "$(./ch.sh --query "SELECT count() FROM ingest_test.rejected_order_events")" 3
./ch.sh --query "SELECT substring(raw_message, 1, 50) AS message, substring(reason, 1, 90) AS why FROM ingest_test.rejected_order_events FORMAT PrettyCompactMonoBlock"
