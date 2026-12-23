# k8s-lab

A data platform on a local Kubernetes cluster, built to learn by hand: a shop that scales, events in Kafka, analytics in ClickHouse, and Airflow with one pod per dbt model. All data is synthetic.

**[▶ Open the runbook: English and Russian](https://aglivin.github.io/k8s-lab/)** · [RUNBOOK.md](RUNBOOK.md) · [RUNBOOK.ru.md](RUNBOOK.ru.md)

```mermaid
flowchart LR
    B[Browser] --> T[Traefik<br/>load balancer] --> A[Shop API<br/>2 to 8 pods] --> P[(Postgres<br/>OLTP)]
    P --> R[Outbox relay] --> K[[Kafka]] --> C[(ClickHouse<br/>OLAP)]
    F[Airflow] -- one pod per model --> D[dbt] --> C
```

| Folder | Owns | Gives to others |
|---|---|---|
| [`k8s-lab-platform`](k8s-lab-platform) | kind cluster, Terraform, Traefik, Kafka, lessons, broken cases | DNS names, secrets, the topic |
| [`k8s-lab-shop`](k8s-lab-shop) | FastAPI shop and Postgres | order events |
| [`k8s-lab-analytics`](k8s-lab-analytics) | ClickHouse, dbt, Airflow | marts |

The folders never call each other's code. They share only a contract: service names, secret names and the event schema.

## Start

Needs Docker with about 20 GB of memory, `kind`, `kubectl`, `helm`, `terraform` and `uv`. Tested on Apple Silicon.

```bash
make up
make stop
make start
```

| App | Address | User |
|---|---|---|
| Shop | http://shop.localhost:8080 | none |
| Airflow | http://airflow.localhost:8080 | `admin` |
| ClickHouse | http://clickhouse.localhost:8080/play | `analytics` |

`make -C k8s-lab-analytics password` prints both passwords. They are generated on your machine and never stored in git.

## Learn

The exercises are in Russian.

1. [Eight Kubernetes lessons](k8s-lab-platform/lessons/README.md)
2. [Ten broken cases](k8s-lab-platform/broken/README.md): find the cause, then read the answer
3. [Terraform](k8s-lab-platform/terraform/STEPS.md)
4. [Shop, load and autoscaling](k8s-lab-shop/STEPS.md), [Postgres locks and indexes](k8s-lab-shop/oltp-lab/STEPS.md)
5. [ClickHouse, dbt and Airflow](k8s-lab-analytics/STEPS.md), [Postgres compared with ClickHouse](k8s-lab-analytics/compare/STEPS.md)

[Guide with theory and quizzes](https://aglivin.github.io/k8s-lab/k8s-lab-guide-ru.html), in Russian.

This is a lab, not a production setup: one replica per database, no TLS, no backups.

## License

[MIT](LICENSE)
