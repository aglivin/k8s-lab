# Shop в Kubernetes: шаги руками

Все команды запускай из папки `k8s-lab-shop`. Сначала сделай alias:

```bash
alias k="kubectl --context kind-k8s-lab -n shop"
```

Имена pod у тебя будут другие. Числа тоже немного другие.

## Как это устроено

```
browser -> Traefik (Ingress) -> Service shop-api -> pods shop-api (2..8) -> Postgres
                                                                              |
                                                       outbox -> relay -> Kafka shop.orders.v1
```

- `Deployment` держит нужное число одинаковых pod.
- `StatefulSet` даёт Postgres постоянное имя и свой диск (`PVC`).
- `Service` даёт один адрес для многих pod.
- `Ingress` пускает HTTP снаружи по имени `shop.localhost`.
- `HPA` добавляет и убирает pod по CPU.
- Outbox: событие сохраняется в той же транзакции, что и заказ. `relay` отправляет его позже.

## 1. Build

```bash
make test
make image
```

`make test` поднимает временный Postgres в Docker и удаляет его.

```
21 passed
```

`make image` собирает `shop-api:0.1.0` и копирует его в nodes кластера.

## 2. Deploy

```bash
make deploy
k get pods -o wide
```

```
NAME                        READY   STATUS      RESTARTS   NODE
migrate-d2ltt               0/1     Completed   0          k8s-lab-worker2
postgres-0                  1/1     Running     0          k8s-lab-worker2
relay-698b5467b6-xwtcv      1/1     Running     0          k8s-lab-worker2
shop-api-98d58f74-856lj     1/1     Running     0          k8s-lab-worker
shop-api-98d58f74-wf9bt     1/1     Running     0          k8s-lab-worker2
```

`migrate` это Job: создал таблицы и закончил. Два pod `shop-api` стоят на разных nodes.

```bash
k get svc,ingress,hpa,pdb
k get endpointslices -l kubernetes.io/service-name=shop-api
```

```
NAME             ADDRESSTYPE   PORTS   ENDPOINTS
shop-api-sxbs2   IPv4          8000    10.244.1.25,10.244.2.41
```

Это список pod, на которые Service отправляет запросы.

## 3. Открой страницу

Открой http://shop.localhost:8080. Нажми `Order` у любого товара.

```
Order 1 created by pod shop-api-98d58f74-856lj
```

## 4. Balancing

Обнови страницу несколько раз. Имя pod вверху меняется. Или так:

```bash
for i in 1 2 3 4 5 6; do curl -s http://shop.localhost:8080/whoami; echo; done
```

```
{"pod":"shop-api-98d58f74-856lj"}
{"pod":"shop-api-98d58f74-856lj"}
{"pod":"shop-api-98d58f74-wf9bt"}
{"pod":"shop-api-98d58f74-wf9bt"}
```

Порядок не строго по очереди: Traefik имеет две копии, каждая считает сама.

## 5. Scale руками

HPA управляет числом pod. Сначала убери его, иначе он вернёт своё число.

```bash
k delete hpa shop-api
k scale deployment shop-api --replicas=4
k get pods -l app=shop-api
```

```
shop-api-78fc7df99f-58lmd   1/1     Running   0          11m
shop-api-78fc7df99f-7qhrp   1/1     Running   0          4s
shop-api-78fc7df99f-bnc27   1/1     Running   0          4s
shop-api-78fc7df99f-wcpjb   1/1     Running   0          11m
```

Новый pod готов за несколько секунд. Верни всё назад:

```bash
k scale deployment shop-api --replicas=2
k apply -f k8s/50-hpa.yaml
```

## 6. Нагрузка и HPA

Подожди минуту после apply. Терминал A:

```bash
k get hpa shop-api -w
```

Терминал B:

```bash
make load SECONDS_LOAD=90 RATE=120
```

В терминале A:

```
shop-api   Deployment/shop-api   cpu: 175%/60%   2     8     2
shop-api   Deployment/shop-api   cpu: 180%/60%   2     8     6
shop-api   Deployment/shop-api   cpu: 2%/60%     2     8     3
shop-api   Deployment/shop-api   cpu: 2%/60%     2     8     2
```

HPA смотрит на CPU относительно `requests` (100m). 175% значит примерно 175m на pod.

С `RATE=120` я видел рост с 2 до 8 pods. С `RATE=40` рост меньше: до 3 или до 6.

Отчёт нагрузки (пример за 60 секунд с `RATE=40`):

```
60 s: 2400 orders created, 1914 paid
requests per pod:
  shop-api-98d58f74-6m7cl          213
  shop-api-98d58f74-856lj          1690
  shop-api-98d58f74-m87jv          212
  shop-api-98d58f74-m9zkb          214
  shop-api-98d58f74-mx6rg          295
  shop-api-98d58f74-wf9bt          1690
latency p50 56 ms, p95 1479 ms
errors: 0
```

- Два старых pod получили больше: новые появились примерно через минуту.
- p95 высокий, пока два pod перегружены. Scaling не мгновенный.
- Без новой нагрузки HPA убирает pod примерно через минуту.

```bash
k describe hpa shop-api
```

Внизу есть events: `New size: 6`, потом `New size: 2`.

## 7. Удали pod под нагрузкой

Терминал A:

```bash
make load
```

Терминал B, пока идёт нагрузка:

```bash
k get pods -l app=shop-api
k delete pod <имя одного pod>
k get pods -l app=shop-api -w
```

Отчёт (два удаления за 40 секунд):

```
40 s: 1000 orders created, 809 paid
errors: 0
```

Почему ноль ошибок:

- `Deployment` сразу создаёт замену.
- `preStop` ждёт 8 секунд, пока Traefik уберёт pod из списка.
- Потом приложение заканчивает начатые запросы и выходит.

## 8. Удали Postgres

```bash
k exec postgres-0 -- psql -U shop -d shop -c "SELECT count(*) FROM orders"
k delete pod postgres-0
k wait --for=condition=ready pod/postgres-0 --timeout=90s
k exec postgres-0 -- psql -U shop -d shop -c "SELECT count(*) FROM orders"
```

```
 4700
pod "postgres-0" deleted from shop namespace
pod/postgres-0 condition met
 4700
```

Pod новый, данные старые: они лежат на `PVC`. Пока Postgres нет, запросы ждут или получают ошибку. Это одна база без реплики.

```bash
k get pvc
```

## 9. События в Kafka

```bash
make events
```

```
199	{"items": [...], "status": "created", "country": "HU", "event_id": "e607c914-...", "order_id": 9, "event_type": "order_created", ...}
199	{"items": [...], "status": "paid", "country": "HU", "event_id": "f3d39e94-...", "order_id": 9, "event_type": "order_paid", ...}
Processed a total of 5 messages
```

Первое число это key (`customer_id`). События одного клиента попадают в одну partition.

## 10. Kafka не отвечает

Саму Kafka не трогаем: она общая. Даём `relay` неправильный адрес.

```bash
k set env deployment/relay KAFKA_BOOTSTRAP_SERVERS=wrong-kafka:9092
make load SECONDS_LOAD=15 RATE=20
k exec postgres-0 -- psql -U shop -d shop -c "SELECT count(*) FROM outbox WHERE sent_at IS NULL"
```

```
errors: 0
 540
```

Заказы принимаются, события ждут в `outbox`. Теперь почини:

```bash
k apply -f k8s/40-relay.yaml
k logs deploy/relay --tail=5
```

```
relay started, Kafka kafka.streaming.svc.cluster.local:9092
sent 200 events
sent 140 events
```

Число ожидающих событий снова `0`.

## 11. Дубликаты

`relay` работает at-least-once: событие может прийти дважды. Сделай это специально:

```bash
k exec postgres-0 -- psql -U shop -d shop -c "UPDATE outbox SET sent_at = NULL WHERE id IN (SELECT id FROM outbox ORDER BY id DESC LIMIT 3)"
k logs deploy/relay --tail=1
```

```
sent 3 events
```

В Kafka теперь 3 копии с тем же `event_id`. Consumer обязан убирать дубликаты по `event_id`.

## 12. Rolling update и rollback

Выкатываем версию, которой не существует.

```bash
k set image deployment/shop-api api=shop-api:0.2.0
k get pods -l app=shop-api
curl -s http://shop.localhost:8080/whoami
```

```
shop-api-76fc9754fb-nnrcs   0/1     ImagePullBackOff   0          25s
shop-api-78fc7df99f-58lmd   1/1     Running            0          11m
shop-api-78fc7df99f-wcpjb   1/1     Running            0          11m
{"pod":"shop-api-78fc7df99f-wcpjb"}
```

Сайт работает: `maxUnavailable: 0` не убирает старые pod, пока новые не готовы. Откат:

```bash
k rollout undo deployment/shop-api
k rollout status deployment/shop-api
```

```
deployment.apps/shop-api rolled back
deployment "shop-api" successfully rolled out
```

`kubectl` покажет Warning про `apply`. После упражнения выполни `k apply -f k8s/30-api.yaml`.

## Дальше

- База руками: `oltp-lab/STEPS.md`.
- `make psql` открывает базу магазина.
- `make clean` удаляет shop и все данные. Kafka и её события остаются.
