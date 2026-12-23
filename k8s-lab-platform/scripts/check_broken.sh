#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS=lessons
TIMEOUT=60
CASES=(01-image-pull 02-crashloop 03-oomkilled 04-pending-resources 05-config-error 06-service-selector 07-readiness 08-liveness 09-pvc-pending 10-rbac)

k() { kubectl --context kind-k8s-lab -n "$NS" "$@"; }
apply() { k apply -f "$ROOT/broken/$1/$2.yaml" >/dev/null; }
remove() { k delete -f "$ROOT/broken/$1/$2.yaml" --ignore-not-found --wait=true >/dev/null; }
recreate() { remove "$1" broken && apply "$1" fixed; }
field() { k get "$1" "$2" -o "jsonpath=$3" 2>/dev/null; }
waiting() { field pod "$1" '{.status.containerStatuses[0].state.waiting.reason}'; }
ready() { k wait --for=condition=Ready "pod/$1" --timeout="${TIMEOUT}s" >/dev/null; }
rolled_out() { k rollout status "deployment/$1" --timeout="${TIMEOUT}s" >/dev/null; }

expect() {
  local want="$1" deadline=$((SECONDS + TIMEOUT)) got=""
  shift
  while ((SECONDS < deadline)); do
    got="$("$@" 2>&1)"
    if grep -Eq -- "$want" <<<"$got"; then
      echo "  ok: $want"
      return 0
    fi
    sleep 1
  done
  echo "  FAIL: expected '$want', got '${got:0:200}'"
  return 1
}

endpoints() { k get endpointslices -l "kubernetes.io/service-name=$1" -o 'jsonpath={range .items[*].endpoints[?(@.conditions.ready==true)]}{.addresses[0]}{"\n"}{end}'; }
endpoint_count() { echo "count=$(endpoints "$1" | grep -c .)"; }
events() { k get events --field-selector "involvedObject.name=$1" -o 'jsonpath={range .items[*]}{.reason}: {.message}{"\n"}{end}'; }
crash_logs() { k logs "$1" --previous 2>&1; k logs "$1" 2>&1; }
http_from() { k exec "$1" -- wget -qO- -T 3 "http://$2" 2>&1; }

case_01-image-pull() {
  apply "$1" broken
  expect '^ImagePullBackOff$' waiting b01-image || return 1
  apply "$1" fixed
  ready b01-image
}

case_02-crashloop() {
  apply "$1" broken
  expect 'BackOff: Back-off restarting failed container' events b02-crash || return 1
  expect '^1$' field pod b02-crash '{.status.containerStatuses[0].lastState.terminated.exitCode}' || return 1
  expect 'DB_HOST is not set' crash_logs b02-crash || return 1
  recreate "$1" && ready b02-crash && expect 'connected to' k logs b02-crash
}

case_03-oomkilled() {
  apply "$1" broken
  expect '^OOMKilled 137$' field pod b03-oom '{.status.containerStatuses[0].lastState.terminated.reason} {.status.containerStatuses[0].lastState.terminated.exitCode}' || return 1
  recreate "$1" && ready b03-oom && expect '^done$' k logs b03-oom
}

case_04-pending-resources() {
  apply "$1" broken
  expect '^Pending$' field pod b04-big '{.status.phase}' || return 1
  expect 'Insufficient cpu' events b04-big || return 1
  recreate "$1" && ready b04-big
}

case_05-config-error() {
  k create secret generic b05-secret --from-literal=password="$(openssl rand -hex 8)" >/dev/null || return 1
  apply "$1" broken
  expect '^CreateContainerConfigError$' waiting b05-config || return 1
  recreate "$1" && ready b05-config
}

case_06-service-selector() {
  apply "$1" broken
  rolled_out b06-web && ready b06-web-client || return 1
  expect '^count=0$' endpoint_count b06-web || return 1
  expect 'refused|timed out' http_from b06-web-client b06-web || return 1
  apply "$1" fixed
  expect '^count=2$' endpoint_count b06-web && expect 'Hostname: b06-web' http_from b06-web-client b06-web
}

case_07-readiness() {
  apply "$1" broken
  ready b07-web-client || return 1
  expect 'Readiness probe failed' k get events -o 'jsonpath={range .items[?(@.involvedObject.kind=="Pod")]}{.involvedObject.name} {.message}{"\n"}{end}' || return 1
  expect '^count=0$' endpoint_count b07-web || return 1
  expect '^Running false' field pod "$(k get pods -l app=b07-web -o 'jsonpath={.items[0].metadata.name}')" '{.status.phase} {.status.containerStatuses[0].ready}' || return 1
  apply "$1" fixed
  rolled_out b07-web && expect '^count=2$' endpoint_count b07-web && expect 'Hostname: b07-web' http_from b07-web-client b07-web
}

case_08-liveness() {
  apply "$1" broken
  expect '^[1-9]' field pod b08-slow '{.status.containerStatuses[0].restartCount}' || return 1
  expect 'Liveness probe failed' events b08-slow || return 1
  recreate "$1" && ready b08-slow || return 1
  sleep 8
  expect '^true 0$' field pod b08-slow '{.status.containerStatuses[0].ready} {.status.containerStatuses[0].restartCount}'
}

case_09-pvc-pending() {
  apply "$1" broken
  expect '^Pending$' field pvc b09-data '{.status.phase}' || return 1
  expect '"fast-ssd" not found' events b09-data || return 1
  recreate "$1" && ready b09-app && expect '^Bound$' field pvc b09-data '{.status.phase}'
}

case_10-rbac() {
  apply "$1" broken
  expect '^Failed$' field pod b10-lister '{.status.phase}' || return 1
  expect 'Forbidden' k logs b10-lister || return 1
  recreate "$1" && expect '^Succeeded$' field pod b10-lister '{.status.phase}' && expect 'b10-lister' k logs b10-lister
}

cleanup() {
  remove "$1" fixed
  if [[ "$1" == 05-config-error ]]; then
    k delete secret b05-secret --ignore-not-found >/dev/null
  fi
}

run_case() {
  local name="$1" result=0
  cleanup "$name"
  "case_$name" "$name" || result=1
  cleanup "$name" || result=1
  return "$result"
}

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
start=$SECONDS
pids=()
for name in "${CASES[@]}"; do
  run_case "$name" >"$logs/$name" 2>&1 &
  pids+=($!)
done

failed=0
for i in "${!CASES[@]}"; do
  if wait "${pids[$i]}"; then status=PASS; else status=FAIL; failed=$((failed + 1)); fi
  echo "$status ${CASES[$i]}"
  cat "$logs/${CASES[$i]}"
done
echo "$((${#CASES[@]} - failed))/${#CASES[@]} passed in $((SECONDS - start))s"
exit $((failed > 0))
