# Analytics: step by step

The data path: `shop` → Kafka → ClickHouse → dbt → marts. Airflow runs dbt.

Open two terminals. Type commands in the first one. Watch the pods in the second one:

```bash
kubectl --context kind-k8s-lab -n airflow get pods -w
```

Run all `make` commands in the `k8s-lab-analytics` folder.

## 1. Deploy everything

```bash
make images
make deploy
```

`make images` builds two images and copies them to the cluster nodes:

- `dbt-shop:0.1.0`: dbt and the models.
- `airflow-lab:0.1.0`: Airflow, Cosmos, the DAG and the `manifest.json` from the first image.

`make deploy` installs ClickHouse and Airflow. Check the result:

```bash
kubectl --context kind-k8s-lab -n analytics get pods,pvc
```

```
pod/clickhouse-0            1/1     Running
pod/clickhouse-init-6zpsn   0/1     Completed   1 (restart)
persistentvolumeclaim/data-clickhouse-0   Bound   5Gi   RWO
```

- `clickhouse-0` stores the data. It is a StatefulSet: the pod name and its disk do not change.
- `clickhouse-init` creates the tables once. It is a Job: it finished its work and stays in `Completed`.
- One restart of the Job is normal. The Job started before the server, failed, and Kubernetes retried it.

Show the passwords. The first line is for Airflow, the second one is for ClickHouse:

```bash
make password
```

| What | Address | Login |
|---|---|---|
| Airflow | http://airflow.localhost:8080 | `admin` |
| ClickHouse | http://clickhouse.localhost:8080/play | `analytics` |

Helm prints `password: admin`. This is the default text of the chart, and it is wrong here.

## 2. Ask ClickHouse a question

```bash
make query
```

```
┌─event_type────┬─events─┐
│ order_paid    │   4000 │
│ order_created │   5000 │
└───────────────┴────────┘
```

Pass your own query in `Q`:

```bash
make query Q="SELECT country, sum(revenue_eur) AS revenue_eur FROM marts.mart_daily_revenue GROUP BY country ORDER BY country"
```

```
┌─country─┬─revenue_eur─┐
│ AT      │     69889.9 │
│ CH      │       74830 │
│ DE      │     69671.9 │
│ HU      │       70760 │
└─────────┴─────────────┘
```

Tables in the `shop` database (file `clickhouse/sql/01_ingest.sql`):

| Table | Role | Similar in Databricks |
|---|---|---|
| `orders_queue` | reads Kafka, stores nothing | `readStream` |
| `orders_queue_to_raw` | moves new rows | `writeStream` |
| `raw_order_events` | stores events | bronze table |
| `rejected_order_events` | stores bad messages and the reason | rescued data |

Revenue counts only the `order_paid` event. An unpaid order gives 0 revenue.

## 3. Look at consumer lag

Lag shows how many messages Kafka already has and ClickHouse has not read yet.

```bash
make lag
```

```
GROUP                  TOPIC           PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG
clickhouse-shop-orders shop.orders.v1  0          1577            1577            0
clickhouse-shop-orders shop.orders.v1  1          1422            1422            0
```

Now add load. In another terminal, run `make load` in the `k8s-lab-shop` folder. Repeat `make lag` right away.

During the load I saw lag from 1 to 8. ClickHouse writes batches every 2 seconds. So the lag grows and drops to 0 again.

## 4. Send a duplicate

Kafka can deliver one event twice. Check this on a separate topic:

```bash
make test-ingest
```

```
OK    unique good events: 3
OK    paid cents, duplicate not counted: 4470
OK    rejected messages: 3
```

The test sent 7 messages: one repeated and three bad. The bad ones went to `rejected_order_events`, the good ones passed.

Now see what `FINAL` does. First stop merges and insert copies of 500 orders:

```bash
clickhouse/ch.sh --query "SYSTEM STOP MERGES raw_order_events; INSERT INTO raw_order_events SELECT * REPLACE(now64(3) AS ingested_at) FROM raw_order_events FINAL WHERE order_id <= 500"
make query Q="SELECT count(), sumIf(total_cents, event_type = 'order_paid') AS cents FROM raw_order_events"
make query Q="SELECT count(), sumIf(total_cents, event_type = 'order_paid') AS cents FROM raw_order_events FINAL"
```

| Query | Rows | Revenue, cents |
|---|---|---|
| without `FINAL` | 9894 | 31288440 (wrong) |
| with `FINAL` | 9000 | 28515180 (correct) |

`ReplacingMergeTree` removes copies later, in the background. `FINAL` removes them during the read. That is why the `stg_order_events` model reads with `FINAL`.

Restore the previous state:

```bash
clickhouse/ch.sh --query "SYSTEM START MERGES raw_order_events; OPTIMIZE TABLE raw_order_events FINAL"
```

## 5. Delete the ClickHouse pod

```bash
kubectl --context kind-k8s-lab -n analytics delete pod clickhouse-0
kubectl --context kind-k8s-lab -n analytics rollout status statefulset/clickhouse
make query
```

The numbers are the same. The pod is new, and the disk (PVC) is the old one. Kafka remembers the offset, so ClickHouse continues from the same place.

## 6. Run the DAG

First run dbt without Airflow, in one pod:

```bash
make dbt-build
```

```
Done. PASS=18 WARN=0 ERROR=0 SKIP=0 NO-OP=0 REUSED=0 TOTAL=18
```

Now do the same through Airflow:

```bash
make dag-run
make dag-status
```

Two kinds of pods appear in the second terminal:

```
shop-analytics-fct-orders-model-build-f4zxsx66   1/1   Running
fct-orders-model-build-3ri4xbuy                  1/1   Running
```

- `shop-analytics-...` is a worker. `KubernetesExecutor` creates it. It waits for dbt and writes the log.
- `fct-orders-...` is a pod with dbt. Cosmos creates it. It runs one model.

The worker disappears after its work. The dbt pod stays so that you can read the log.

One run gave 6 pods for 6 models and 3 pods for tests with several sources. It took 84 seconds.

The same dbt in one pod took 0.5 seconds plus startup. A pod per model costs time. In return you get:

- separate memory for each model;
- a retry of one model, not of the whole project;
- a separate log for each model.

## 7. Read the log of one pod

```bash
kubectl --context kind-k8s-lab -n airflow get pods -l app=dbt
kubectl --context kind-k8s-lab -n airflow logs <pod name>
```

The same log is in the Airflow UI: DAG `shop_analytics` → run → task → Logs.

See which command ran in the pod and how much memory it got:

```bash
kubectl --context kind-k8s-lab -n airflow describe pod <pod name>
```

## 8. Break a model

Open `dbt/models/marts/fct_orders.sql`. Replace `any(total_cents)` with `any(total_cent)`. Then:

```bash
make dbt-image
make dag-run
```

Only SQL changes, so leave the Airflow image alone. A new model or a new dependency requires `make images deploy`.

After a minute, look at the pods:

```
stg-order-events-model-build-yphvr6l9   0/1   Completed
fct-orders-model-build-ktpxxn1c         0/1   Error
fct-orders-model-build-ri08fw0t         0/1   Error
```

There are two pods with `Error`: Airflow retried the task once. The next tasks got `upstream_failed`. Read the log:

```
Database Error in model fct_orders (models/marts/fct_orders.sql)
Unknown expression or function identifier `total_cent` ... Maybe you meant: ['total_cents']
```

`Error` means that the program in the pod exited with an error on its own. The reason is always in the log.

Fix it:

```bash
git checkout dbt/models/marts/fct_orders.sql
make dbt-image
make dag-run
```

## 9. Give a model too little memory

```bash
make dag-run MEMORY=64Mi
```

```
stg-order-events-model-build-y73rrfwu   0/1   OOMKilled
```

The log is empty. The program did not have time to write anything. Kubernetes knows the reason, dbt does not:

```bash
kubectl --context kind-k8s-lab -n airflow describe pod <pod name>
```

```
State:      Terminated
  Reason:   OOMKilled
  Exit Code: 137
Limits:
  memory:  64Mi
```

The rule: if the log has an error, look in the code. If the log is empty and the exit code is 137, check the memory.

Fix it: run with the normal memory.

```bash
make dag-run
```

## 10. Compare with the shop

The command in `compare/STEPS.md` asks Postgres and ClickHouse the same question. At lag 0 the answers are equal:

| | Orders | Paid | Revenue, cents |
|---|---|---|---|
| Postgres | 5000 | 4000 | 28515180 |
| ClickHouse | 5000 | 4000 | 28515180 |

## 11. Clean up

```bash
make clean-pods
make clean
```

`make clean-pods` deletes only the finished dbt pods. `make clean` deletes ClickHouse, Airflow and their disks together with the data.

After `make clean` the tables are empty. `make deploy` creates them again, but Kafka remembers the old offset. To read the topic from the start, reset the offset first:

```bash
kubectl --context kind-k8s-lab -n streaming exec kafka-0 -- /opt/kafka/bin/kafka-consumer-groups.sh \
  --bootstrap-server kafka.streaming.svc.cluster.local:9092 --delete --group clickhouse-shop-orders
```

## How production differs

- ClickHouse: several replicas and an operator, or a managed service.
- Images: a registry and a new tag for each version. Here we overwrite one tag, which is only for the lab.
- Airflow logs: object storage. Here it is a single disk, so all Airflow pods run on one node.
