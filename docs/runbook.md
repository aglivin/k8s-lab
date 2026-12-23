# Runbook

Same content with copy buttons: [interactive page](https://aglivin.github.io/k8s-lab/).

Run all commands in the root folder of the repository.

## Start

```bash
docker desktop start
make start
```

Everything is ready after about two minutes. The data is still there.

## Stop

```bash
make stop
docker desktop stop
```

## First installation

Docker Desktop needs 20 GB of memory (Settings → Resources).

```bash
brew install kind kubectl helm k9s uv
brew install hashicorp/tap/terraform
make up
```

## Check

```bash
kubectl config use-context kind-k8s-lab
make status
make -C k8s-lab-analytics password
```

Good: three nodes are `Ready`, pods are `Running` or `Completed`. The first password is Airflow (`admin`), the second is ClickHouse (`analytics`).

| App | Address |
|---|---|
| Shop | http://shop.localhost:8080 |
| Airflow | http://airflow.localhost:8080 |
| ClickHouse | http://clickhouse.localhost:8080/play |

## Common tasks

| Task | Command |
|---|---|
| Scale from 2 to 8 pods under load | `make -C k8s-lab-shop load SECONDS_LOAD=90 RATE=120` |
| Open Postgres | `make -C k8s-lab-shop psql` |
| Show Kafka events | `make -C k8s-lab-shop events` |
| Run the dbt models | `make -C k8s-lab-analytics dag-run` |
| Show Kafka lag of ClickHouse | `make -C k8s-lab-analytics lag` |
| Clean up after the lessons | `make -C k8s-lab-platform lesson-clean` |

## Something is broken

```bash
kubectl get pods -A
kubectl -n NAMESPACE describe pod POD
kubectl -n NAMESPACE logs POD --previous
```

| You see | Do this |
|---|---|
| `Cannot connect to the Docker daemon` | `docker desktop start` |
| Pages do not open right after the start | wait two minutes, then `make status` |
| `OOMKilled`, exit code 137 | raise the memory limit of the pod |
| `Pending` | check Docker memory, lower the requests |
| `ImagePullBackOff` for a lab image | `make -C k8s-lab-shop image`, `make -C k8s-lab-analytics images` |

## Start again from zero

This deletes all lab data. The code stays.

```bash
make -C k8s-lab-platform down
make up
```
