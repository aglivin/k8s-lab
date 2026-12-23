# k8s-lab-analytics

ClickHouse reads order events from Kafka, dbt builds the marts, Airflow runs one pod per dbt model.

Needs a running cluster from `k8s-lab-platform`. Orders come from `k8s-lab-shop`.

```bash
make images
make deploy
make dag-run
make query
make password
```

- http://airflow.localhost:8080, user `admin`
- http://clickhouse.localhost:8080/play, user `analytics`

| Folder | Content |
|---|---|
| `clickhouse/` | StatefulSet, Ingress, Kafka ingestion SQL, ingestion test |
| `dbt/` | 6 models and 12 tests |
| `airflow/` | image, DAG `shop_analytics`, Helm values, metadata Postgres |
| `compare/` | same questions on Postgres and ClickHouse with 5 million rows |

Hands-on guide in Russian: [STEPS.md](STEPS.md), [compare/STEPS.md](compare/STEPS.md).
