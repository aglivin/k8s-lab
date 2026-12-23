# Architecture

[![Platform architecture](diagrams/architecture.svg)](https://aglivin.github.io/k8s-lab/diagrams/architecture.svg)

## One order, step by step

1. The browser calls `shop.localhost:8080`. kind maps the port to Traefik, and Traefik picks a `shop-api` pod.
2. [`create_order`](../k8s-lab-shop/app/orders.py) checks the stock, writes the order and writes an event to the `outbox` table. All of it is one transaction.
3. The [relay](../k8s-lab-shop/app/relay.py) reads unsent events, sends them to Kafka and marks them as sent only after Kafka confirms.
4. ClickHouse reads the topic with its [Kafka engine](../k8s-lab-analytics/clickhouse/sql/01_ingest.sql). Good messages go to `raw_order_events`, bad ones go to `rejected_order_events` with the reason.
5. dbt builds [staging](../k8s-lab-analytics/dbt/models/staging) and [marts](../k8s-lab-analytics/dbt/models/marts). Airflow starts [one pod per model](../k8s-lab-analytics/airflow/dags/shop_analytics.py).

## When a part fails

[![Order flow and failures](diagrams/order-flow.svg)](https://aglivin.github.io/k8s-lab/diagrams/order-flow.svg)

| Failure | What happens | Proof |
|---|---|---|
| The client sends the same order twice | It gets the first order back | `test_idempotency_key_under_concurrency` in [test_orders.py](../k8s-lab-shop/tests/test_orders.py) |
| Many buyers want the last items | Stock never goes below zero | `test_concurrent_orders_never_oversell` in [test_orders.py](../k8s-lab-shop/tests/test_orders.py) |
| Kafka is down | Orders are accepted, events wait in the outbox | `test_broker_down_keeps_rows_unsent` in [test_relay.py](../k8s-lab-shop/tests/test_relay.py) |
| Kafka delivers twice | Revenue counts once | [assert_revenue_not_doubled.sql](../k8s-lab-analytics/dbt/tests/assert_revenue_not_doubled.sql), [ingest_test.sh](../k8s-lab-analytics/clickhouse/tests/ingest_test.sh) |
| A message is not valid JSON | It goes to the rejected table, the stream goes on | [ingest_test.sh](../k8s-lab-analytics/clickhouse/tests/ingest_test.sh) |

## Kubernetes

[![Namespaces and workloads](diagrams/cluster.svg)](https://aglivin.github.io/k8s-lab/diagrams/cluster.svg)

| Namespace | Workloads | Created by |
|---|---|---|
| `traefik` | Traefik, 2 replicas | [Terraform and Helm](../k8s-lab-platform/terraform/02-platform/helm.tf) |
| `shop` | `shop-api`, `relay`, `postgres`, Job `migrate` | [manifests](../k8s-lab-shop/k8s) |
| `streaming` | `kafka`, Job `create-topics` | [manifests](../k8s-lab-platform/kafka) |
| `analytics` | `clickhouse`, Jobs `clickhouse-init` and `dbt-build` | [Kustomize](../k8s-lab-analytics/clickhouse/kustomization.yaml) |
| `airflow` | Airflow, its Postgres, one pod per dbt model | [Helm values](../k8s-lab-analytics/airflow/values.yaml) |
| `lessons` | Exercises and broken cases | [lessons](../k8s-lab-platform/lessons), [broken](../k8s-lab-platform/broken) |

## Contract between the parts

| Contract | Value | Owner |
|---|---|---|
| Topic | `shop.orders.v1`, 6 partitions, key `customer_id` | platform |
| Event | JSON with `event_id`, `event_type`, `occurred_at` and the full order | shop, checked by `test_event_matches_contract` |
| Secrets | `postgres-credentials`, `clickhouse-credentials` | platform, random values from [Terraform](../k8s-lab-platform/terraform/02-platform/credentials.tf) |
| Addresses | `kafka.streaming.svc.cluster.local:9092` and other service names | the part that owns the service |

The version is in the topic name. A breaking change of the event gets a new topic, `shop.orders.v2`, and consumers move one by one.

## Diagrams

The SVG files are generated. Change a file in [`diagrams/specs`](diagrams/specs) and run `make diagrams`. A test checks that every box points to existing code.
