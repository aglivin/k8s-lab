# k8s-lab

[![ci](https://github.com/aglivin/k8s-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/aglivin/k8s-lab/actions/workflows/ci.yml)
[![license](https://img.shields.io/badge/license-MIT-0b63ce)](LICENSE)
![Kubernetes](https://img.shields.io/badge/Kubernetes-kind-326CE5?logo=kubernetes&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A5%201.9-7B42BC?logo=terraform&logoColor=white)
![Kafka](https://img.shields.io/badge/Kafka-4.3%20KRaft-231F20?logo=apachekafka&logoColor=white)
![Postgres](https://img.shields.io/badge/Postgres-18-4169E1?logo=postgresql&logoColor=white)
![ClickHouse](https://img.shields.io/badge/ClickHouse-26.8-FFCC01?logo=clickhouse&logoColor=black)
![dbt](https://img.shields.io/badge/dbt-ClickHouse-FF694B?logo=dbt&logoColor=white)
![Airflow](https://img.shields.io/badge/Airflow-3.2%20%2B%20Cosmos-017CEE?logo=apacheairflow&logoColor=white)

A complete data platform on a local Kubernetes cluster: a shop that scales under load, order events in Kafka, analytics in ClickHouse, and Airflow that runs every dbt model in its own pod. One command builds it. On every change, CI builds everything except Airflow on a fresh cluster and checks that revenue in ClickHouse equals revenue in Postgres to the cent. All data is synthetic.

## Architecture

[![Platform architecture: shop, streaming, analytics, orchestration, quality and platform as code](docs/diagrams/architecture.svg)](https://aglivin.github.io/k8s-lab/diagrams/architecture.svg)

The dots show the direction of the data. Click the diagram to open it full size, then click a box to open its code.

| View | What it shows |
|---|---|
| [One order](https://aglivin.github.io/k8s-lab/diagrams/order-flow.svg) | The path of an order and five failures that must not lose or double it |
| [Kubernetes](https://aglivin.github.io/k8s-lab/diagrams/cluster.svg) | Namespaces, workloads and the shared contract |
| [CI](https://aglivin.github.io/k8s-lab/diagrams/ci.svg) | Static checks, tests and the end-to-end run |

Details: [architecture](docs/architecture.md) · [design decisions](docs/decisions.md) · [testing](docs/testing.md) · [runbook](docs/runbook.md) · [limits](docs/limits.md)

## What it demonstrates

| Problem | Solution here | Code |
|---|---|---|
| Database and Kafka must not disagree | Transactional outbox, relay with `SKIP LOCKED`, `acks=all` | [`relay.py`](k8s-lab-shop/app/relay.py) |
| A client retries, two buyers want the last item | Idempotency key, row locks in a fixed order | [`orders.py`](k8s-lab-shop/app/orders.py) |
| Kafka delivers an event twice | `ReplacingMergeTree`, `FINAL`, a dbt test on revenue | [`01_ingest.sql`](k8s-lab-analytics/clickhouse/sql/01_ingest.sql) |
| One bad message must not stop the stream | Rejected table with the reason | [`01_ingest.sql`](k8s-lab-analytics/clickhouse/sql/01_ingest.sql) |
| Traffic grows | HPA from 2 to 8 pods, probes, rolling update, disruption budget | [`k8s/`](k8s-lab-shop/k8s) |
| One failed dbt model must not hide the others | `KubernetesExecutor` and Cosmos: each model runs, retries and logs in its own pod | [`shop_analytics.py`](k8s-lab-analytics/airflow/dags/shop_analytics.py) |
| The platform must be repeatable | Terraform for the cluster, namespaces, shared secrets, Traefik and metrics-server | [`terraform/`](k8s-lab-platform/terraform) |
| Containers should have few rights | Non-root user, read-only file system, no capabilities | [`30-api.yaml`](k8s-lab-shop/k8s/30-api.yaml) |

## Results

Measured in December 2026 on an Apple Silicon laptop, Docker with 8 CPUs and 20 GB of memory.

| What | Result | How to repeat |
|---|---|---|
| Autoscaling | 2 → 8 pods, 8,400 orders in 70 s, 0 errors, p95 8 ms | `make -C k8s-lab-shop load SECONDS_LOAD=70 RATE=120` |
| Reconciliation | 12,000 orders, 9,629 paid, 692,704.20 EUR, equal in Postgres and ClickHouse | `make reconcile` |
| Sum by country, 5 million rows | ClickHouse 84 ms, Postgres 559 ms | `make -C k8s-lab-analytics compare` |
| One order by id, 5 million rows | Postgres 0.07 ms, ClickHouse 52 ms | same command |
| Broken cases | 10 of 10 fail as described and heal after the fix | `make -C k8s-lab-platform check-broken` |
| Empty machine to full platform | about 5 minutes with cached base images | `make up` |

Load numbers change from run to run. The two rows on 5 million rows are the reason for two databases: [the comparison](k8s-lab-analytics/compare/STEPS.md).

## Quick start

You need Docker with 20 GB of memory, `kind`, `kubectl`, `helm`, `terraform` and `uv`.

```bash
git clone https://github.com/aglivin/k8s-lab.git
cd k8s-lab
make up
make -C k8s-lab-shop load
make -C k8s-lab-analytics dag-run
make reconcile
```

`dag-run` only starts the DAG. Wait until `make -C k8s-lab-analytics dag-status` shows `success`, then run `make reconcile`.

| App | Address | User |
|---|---|---|
| Shop | http://shop.localhost:8080 | none |
| Airflow | http://airflow.localhost:8080 | `admin` |
| ClickHouse | http://clickhouse.localhost:8080/play | `analytics` |

`make -C k8s-lab-analytics password` prints the passwords. They are generated on your machine and are not in git. `make stop` frees the memory and keeps the data. `make help` lists all commands.

## Where to start

| You have | Open |
|---|---|
| 2 minutes | The diagram above and [design decisions](docs/decisions.md) |
| 10 minutes | [`orders.py`](k8s-lab-shop/app/orders.py), [`relay.py`](k8s-lab-shop/app/relay.py), [`shop_analytics.py`](k8s-lab-analytics/airflow/dags/shop_analytics.py), then the [last CI run](https://github.com/aglivin/k8s-lab/actions/workflows/ci.yml) |
| An hour | `make up`, then the [shop](k8s-lab-shop/STEPS.md) and the [analytics](k8s-lab-analytics/STEPS.md) walkthrough |

## Learn Kubernetes with it

Every exercise shows the command, the real output and the reason.

1. [Eight lessons](k8s-lab-platform/lessons/README.md): pod, deployment, service, ingress, config, storage, autoscaling, jobs
2. [Ten broken cases](k8s-lab-platform/broken/README.md): find the cause, then open the answer
3. [Terraform](k8s-lab-platform/terraform/STEPS.md): state, plan, drift, replace
4. [Postgres locks and indexes](k8s-lab-shop/oltp-lab/STEPS.md)

## Repository map

| Folder | Owns | Gives to others |
|---|---|---|
| [`k8s-lab-platform`](k8s-lab-platform) | Cluster, Terraform, Traefik, Kafka, lessons, broken cases | DNS names, secrets, the topic |
| [`k8s-lab-shop`](k8s-lab-shop) | FastAPI shop, Postgres, relay | Order events |
| [`k8s-lab-analytics`](k8s-lab-analytics) | ClickHouse, dbt, Airflow | Marts |
| [`docs`](docs) | Architecture, decisions, testing, runbook, limits, diagrams | |

The three parts never import each other's code. They share only a contract: service names, secret names and the event schema.

## Known limits

This is a lab, not a production setup: one replica per database, no TLS, no backups, no alerting. What production would need: [limits](docs/limits.md).

## Author and license

Created by Andrei Glivinschi ([@aglivin](https://github.com/aglivin)). [MIT License](LICENSE).
