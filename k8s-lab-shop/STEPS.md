# Shop on Kubernetes: hands-on steps

Run all commands from the `k8s-lab-shop` folder. First, create an alias:

```bash
alias k="kubectl --context kind-k8s-lab -n shop"
```

Your pod names will differ. Some numbers will differ a little too.

## How it works

```
browser -> Traefik (Ingress) -> Service shop-api -> pods shop-api (2..8) -> Postgres
                                                                              |
                                                       outbox -> relay -> Kafka shop.orders.v1
```

- A `Deployment` keeps the required number of identical pods.
- A `StatefulSet` gives Postgres a stable name and its own disk (`PVC`).
- A `Service` gives one address to many pods.
- An `Ingress` lets HTTP in from outside under the name `shop.localhost`.
- The `HPA` adds and removes pods based on CPU.
- Outbox: the app saves the event in the same transaction as the order. `relay` sends it later.

## 1. Build

```bash
make test
make image
```

`make test` starts a temporary Postgres in Docker and removes it afterwards.

```
21 passed
```

`make image` builds `shop-api:0.1.0` and copies it to the cluster nodes.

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

`migrate` is a Job: it created the tables and finished. The two `shop-api` pods run on different nodes.

```bash
k get svc,ingress,hpa,pdb
k get endpointslices -l kubernetes.io/service-name=shop-api
```

```
NAME             ADDRESSTYPE   PORTS   ENDPOINTS
shop-api-sxbs2   IPv4          8000    10.244.1.25,10.244.2.41
```

This is the list of pods that the Service sends requests to.

## 3. Open the page

Open http://shop.localhost:8080. Click `Order` on any product.

```
Order 1 created by pod shop-api-98d58f74-856lj
```

## 4. Balancing

Refresh the page a few times. The pod name at the top changes. Or do this:

```bash
for i in 1 2 3 4 5 6; do curl -s http://shop.localhost:8080/whoami; echo; done
```

```
{"pod":"shop-api-98d58f74-856lj"}
{"pod":"shop-api-98d58f74-856lj"}
{"pod":"shop-api-98d58f74-wf9bt"}
{"pod":"shop-api-98d58f74-wf9bt"}
```

The order is not strict round-robin: Traefik has two replicas, and each one counts on its own.

## 5. Scale by hand

The HPA controls the number of pods. Delete it first, or it restores its own number.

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

A new pod is ready in a few seconds. Restore the previous state:

```bash
k scale deployment shop-api --replicas=2
k apply -f k8s/50-hpa.yaml
```

## 6. Load and HPA

Wait a minute after the apply. Terminal A:

```bash
k get hpa shop-api -w
```

Terminal B:

```bash
make load SECONDS_LOAD=90 RATE=120
```

In terminal A:

```
shop-api   Deployment/shop-api   cpu: 175%/60%   2     8     2
shop-api   Deployment/shop-api   cpu: 180%/60%   2     8     6
shop-api   Deployment/shop-api   cpu: 2%/60%     2     8     3
shop-api   Deployment/shop-api   cpu: 2%/60%     2     8     2
```

The HPA measures CPU relative to `requests` (100m). 175% means about 175m per pod.

With `RATE=120` I saw growth from 2 to 8 pods. With `RATE=40` the growth is smaller: up to 3 or up to 6.

Load report (an example for 60 seconds with `RATE=40`):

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

- The two old pods got more requests: the new ones appeared after about a minute.
- p95 is high while two pods are overloaded. Scaling is not instant.
- Without new load, the HPA removes pods after about a minute.

```bash
k describe hpa shop-api
```

At the bottom you see events: `New size: 6`, then `New size: 2`.

## 7. Delete a pod under load

Terminal A:

```bash
make load
```

Terminal B, while the load is running:

```bash
k get pods -l app=shop-api
k delete pod <name of one pod>
k get pods -l app=shop-api -w
```

Report (two deletions in 40 seconds):

```
40 s: 1000 orders created, 809 paid
errors: 0
```

Why there are zero errors:

- The `Deployment` creates a replacement immediately.
- `preStop` waits 8 seconds while Traefik removes the pod from its list.
- Then the app finishes the requests in progress and exits.

## 8. Delete Postgres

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

The pod is new, the data is the same: it lives on the `PVC`. While Postgres is down, requests wait or get an error. This is a single database without a replica.

```bash
k get pvc
```

## 9. Events in Kafka

```bash
make events
```

```
199	{"items": [...], "status": "created", "country": "HU", "event_id": "e607c914-...", "order_id": 9, "event_type": "order_created", ...}
199	{"items": [...], "status": "paid", "country": "HU", "event_id": "f3d39e94-...", "order_id": 9, "event_type": "order_paid", ...}
Processed a total of 5 messages
```

The first number is the key (`customer_id`). Events of one customer go to the same partition.

## 10. Kafka does not respond

Do not touch Kafka itself: it is shared. Give `relay` a wrong address instead.

```bash
k set env deployment/relay KAFKA_BOOTSTRAP_SERVERS=wrong-kafka:9092
make load SECONDS_LOAD=15 RATE=20
k exec postgres-0 -- psql -U shop -d shop -c "SELECT count(*) FROM outbox WHERE sent_at IS NULL"
```

```
errors: 0
 540
```

The shop still accepts orders, and the events wait in `outbox`. Now fix it:

```bash
k apply -f k8s/40-relay.yaml
k logs deploy/relay --tail=5
```

```
relay started, Kafka kafka.streaming.svc.cluster.local:9092
sent 200 events
sent 140 events
```

The number of pending events is `0` again.

## 11. Duplicates

`relay` works at-least-once: an event can arrive twice. Make this happen on purpose:

```bash
k exec postgres-0 -- psql -U shop -d shop -c "UPDATE outbox SET sent_at = NULL WHERE id IN (SELECT id FROM outbox ORDER BY id DESC LIMIT 3)"
k logs deploy/relay --tail=1
```

```
sent 3 events
```

Kafka now holds 3 copies with the same `event_id`. The consumer must remove duplicates by `event_id`.

## 12. Rolling update and rollback

Roll out a version that does not exist.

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

The site works: `maxUnavailable: 0` keeps the old pods until the new ones are ready. Roll back:

```bash
k rollout undo deployment/shop-api
k rollout status deployment/shop-api
```

```
deployment.apps/shop-api rolled back
deployment "shop-api" successfully rolled out
```

`kubectl` shows a Warning about `apply`. After the exercise, run `k apply -f k8s/30-api.yaml`.

## Next

- The database by hand: `oltp-lab/STEPS.md`.
- `make psql` opens the shop database.
- `make clean` deletes the shop and all its data. Kafka and its events stay.
