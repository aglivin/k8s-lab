# Аналитика: шаг за шагом

Путь данных: `shop` → Kafka → ClickHouse → dbt → marts. Airflow запускает dbt.

Открой два терминала. В первом вводи команды. Во втором смотри на pods:

```bash
kubectl --context kind-k8s-lab -n airflow get pods -w
```

Все команды `make` запускай в папке `k8s-lab-analytics`.

## 1. Разверни всё

```bash
make images
make deploy
```

`make images` собирает два images и копирует их в nodes кластера:

- `dbt-shop:0.1.0`: dbt и модели.
- `airflow-lab:0.1.0`: Airflow, Cosmos, DAG и `manifest.json` из первого image.

`make deploy` ставит ClickHouse и Airflow. Проверь результат:

```bash
kubectl --context kind-k8s-lab -n analytics get pods,pvc
```

```
pod/clickhouse-0            1/1     Running
pod/clickhouse-init-6zpsn   0/1     Completed   1 (restart)
persistentvolumeclaim/data-clickhouse-0   Bound   5Gi   RWO
```

- `clickhouse-0` хранит данные. Это StatefulSet: имя pod и его диск не меняются.
- `clickhouse-init` один раз создаёт таблицы. Это Job: он закончил работу и стоит в `Completed`.
- Один restart у Job нормален. Job стартовал раньше сервера, упал, и Kubernetes повторил попытку.

Покажи пароли. Первая строка для Airflow, вторая для ClickHouse:

```bash
make password
```

| Что | Адрес | Логин |
|---|---|---|
| Airflow | http://airflow.localhost:8080 | `admin` |
| ClickHouse | http://clickhouse.localhost:8080/play | `analytics` |

Helm печатает `password: admin`. Это текст chart по умолчанию, он здесь неверный.

## 2. Задай вопрос ClickHouse

```bash
make query
```

```
┌─event_type────┬─events─┐
│ order_paid    │   4000 │
│ order_created │   5000 │
└───────────────┴────────┘
```

Свой запрос передай в `Q`:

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

Таблицы в базе `shop` (файл `clickhouse/sql/01_ingest.sql`):

| Таблица | Роль | Похоже в Databricks |
|---|---|---|
| `orders_queue` | читает Kafka, ничего не хранит | `readStream` |
| `orders_queue_to_raw` | переносит новые строки | `writeStream` |
| `raw_order_events` | хранит события | bronze table |
| `rejected_order_events` | хранит плохие сообщения и причину | rescued data |

Revenue считаем только по событию `order_paid`. Неоплаченный заказ даёт revenue 0.

## 3. Посмотри consumer lag

Lag показывает, сколько сообщений Kafka уже имеет, а ClickHouse ещё не прочитал.

```bash
make lag
```

```
GROUP                  TOPIC           PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG
clickhouse-shop-orders shop.orders.v1  0          1577            1577            0
clickhouse-shop-orders shop.orders.v1  1          1422            1422            0
```

Теперь дай нагрузку. В другом терминале запусти `make load` в папке `k8s-lab-shop`. Сразу повтори `make lag`.

Во время нагрузки я видел lag от 1 до 8. ClickHouse пишет пачками каждые 2 секунды. Поэтому lag растёт и снова падает до 0.

## 4. Отправь дубликат

Kafka может доставить одно событие дважды. Проверь это на отдельном topic:

```bash
make test-ingest
```

```
OK    unique good events: 3
OK    paid cents, duplicate not counted: 4470
OK    rejected messages: 3
```

Тест отправил 7 сообщений: одно повторное и три плохих. Плохие попали в `rejected_order_events`, хорошие прошли.

Теперь посмотри, что даёт `FINAL`. Сначала останови merge и вставь копии 500 заказов:

```bash
clickhouse/ch.sh --query "SYSTEM STOP MERGES raw_order_events; INSERT INTO raw_order_events SELECT * REPLACE(now64(3) AS ingested_at) FROM raw_order_events FINAL WHERE order_id <= 500"
make query Q="SELECT count(), sumIf(total_cents, event_type = 'order_paid') AS cents FROM raw_order_events"
make query Q="SELECT count(), sumIf(total_cents, event_type = 'order_paid') AS cents FROM raw_order_events FINAL"
```

| Запрос | Строки | Revenue, cents |
|---|---|---|
| без `FINAL` | 9894 | 31288440 (неверно) |
| с `FINAL` | 9000 | 28515180 (верно) |

`ReplacingMergeTree` удаляет копии позже, в фоне. `FINAL` убирает их прямо при чтении. Поэтому модель `stg_order_events` читает с `FINAL`.

Верни всё на место:

```bash
clickhouse/ch.sh --query "SYSTEM START MERGES raw_order_events; OPTIMIZE TABLE raw_order_events FINAL"
```

## 5. Удали pod ClickHouse

```bash
kubectl --context kind-k8s-lab -n analytics delete pod clickhouse-0
kubectl --context kind-k8s-lab -n analytics rollout status statefulset/clickhouse
make query
```

Цифры те же. Pod новый, а диск (PVC) старый. Kafka помнит offset, поэтому ClickHouse продолжает с того же места.

## 6. Запусти DAG

Сначала запусти dbt без Airflow, одним pod:

```bash
make dbt-build
```

```
Done. PASS=18 WARN=0 ERROR=0 SKIP=0 NO-OP=0 REUSED=0 TOTAL=18
```

Теперь то же через Airflow:

```bash
make dag-run
make dag-status
```

Во втором терминале появляются pods двух видов:

```
shop-analytics-fct-orders-model-build-f4zxsx66   1/1   Running
fct-orders-model-build-3ri4xbuy                  1/1   Running
```

- `shop-analytics-...` это worker. Его создаёт `KubernetesExecutor`. Он ждёт dbt и пишет log.
- `fct-orders-...` это pod с dbt. Его создаёт Cosmos. В нём работает одна модель.

Worker исчезает после работы. Pod с dbt остаётся, чтобы ты прочитал log.

Один запуск дал 6 pods для 6 моделей и 3 pods для тестов с несколькими источниками. Он занял 84 секунды.

Тот же dbt одним pod занял 0,5 секунды плюс старт. Pod на модель стоит времени. Взамен ты получаешь:

- свою память для каждой модели;
- retry одной модели, а не всего проекта;
- отдельный log для каждой модели.

## 7. Прочитай log одного pod

```bash
kubectl --context kind-k8s-lab -n airflow get pods -l app=dbt
kubectl --context kind-k8s-lab -n airflow logs <имя pod>
```

Тот же log есть в Airflow UI: DAG `shop_analytics` → run → task → Logs.

Посмотри, какая команда работала в pod и сколько памяти он получил:

```bash
kubectl --context kind-k8s-lab -n airflow describe pod <имя pod>
```

## 8. Сломай модель

Открой `dbt/models/marts/fct_orders.sql`. Замени `any(total_cents)` на `any(total_cent)`. Затем:

```bash
make dbt-image
make dag-run
```

Меняется только SQL, поэтому image Airflow не трогай. Новая модель или новая связь требует `make images deploy`.

Через минуту посмотри на pods:

```
stg-order-events-model-build-yphvr6l9   0/1   Completed
fct-orders-model-build-ktpxxn1c         0/1   Error
fct-orders-model-build-ri08fw0t         0/1   Error
```

Два pods с `Error`: Airflow повторил задачу один раз. Следующие задачи получили `upstream_failed`. Прочитай log:

```
Database Error in model fct_orders (models/marts/fct_orders.sql)
Unknown expression or function identifier `total_cent` ... Maybe you meant: ['total_cents']
```

`Error` значит: программа в pod сама закончила работу с ошибкой. Причина всегда в log.

Почини:

```bash
git checkout dbt/models/marts/fct_orders.sql
make dbt-image
make dag-run
```

## 9. Дай модели мало памяти

```bash
make dag-run MEMORY=64Mi
```

```
stg-order-events-model-build-y73rrfwu   0/1   OOMKilled
```

Log пустой. Программа не успела ничего написать. Причину знает Kubernetes, а не dbt:

```bash
kubectl --context kind-k8s-lab -n airflow describe pod <имя pod>
```

```
State:      Terminated
  Reason:   OOMKilled
  Exit Code: 137
Limits:
  memory:  64Mi
```

Правило: есть log с ошибкой, ищи в коде. Log пустой и код 137, проверь память.

Почини: запусти с обычной памятью.

```bash
make dag-run
```

## 10. Сравни с магазином

Команда в `compare/STEPS.md` задаёт один вопрос Postgres и ClickHouse. При lag 0 ответы равны:

| | Заказы | Оплачены | Revenue, cents |
|---|---|---|---|
| Postgres | 5000 | 4000 | 28515180 |
| ClickHouse | 5000 | 4000 | 28515180 |

## 11. Убери за собой

```bash
make clean-pods
make clean
```

`make clean-pods` удаляет только законченные pods с dbt. `make clean` удаляет ClickHouse, Airflow и их диски вместе с данными.

После `make clean` таблицы пустые. `make deploy` создаёт их снова, но Kafka помнит старый offset. Чтобы прочитать topic с начала, сначала сбрось offset:

```bash
kubectl --context kind-k8s-lab -n streaming exec kafka-0 -- /opt/kafka/bin/kafka-consumer-groups.sh \
  --bootstrap-server kafka.streaming.svc.cluster.local:9092 --delete --group clickhouse-shop-orders
```

## В production по-другому

- ClickHouse: несколько replicas и operator, или managed service.
- Images: registry и новый tag на каждую версию. Здесь мы перезаписываем один tag, это только для lab.
- Logs Airflow: object storage. Здесь это один диск, поэтому все pods Airflow живут на одном node.
