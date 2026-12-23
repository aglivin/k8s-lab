# Поломка 04: pod вечно Pending

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/04-pending-resources/broken.yaml
kubectl get pod -n lessons b04-big
```

Симптом:

```text
NAME      READY   STATUS    RESTARTS   AGE
b04-big   0/1     Pending   0          10s
```

## Подсказки

1. `Pending` значит: pod еще не получил node.
2. Решает планировщик. Читай его события.
3. Сравни `requests` с `Allocatable` у node.

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl describe pod -n lessons b04-big | tail -4
kubectl describe node k8s-lab-worker | grep -A8 '^Allocatable'
```

```text
Warning  FailedScheduling  default-scheduler  0/3 nodes are available: 1 node(s) had untolerated taint(s), 2 Insufficient cpu, 2 Insufficient memory. ...
Allocatable:
  cpu:                8
  memory:             20449584Ki
```

### Почему

Pod просит 64 CPU и 100Gi. Такой node нет. Третья node это control-plane: ее `taint` не пускает обычные pod.

Планировщик смотрит на `requests`, а не на реальную загрузку.

### Исправление

```bash
kubectl delete -n lessons -f broken/04-pending-resources/broken.yaml
kubectl apply -n lessons -f broken/04-pending-resources/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b04-big --timeout=60s
```

```text
pod/b04-big condition met
```

### Где встретит data engineer

- Spark job просит 50 executor по 16 GB. Часть executor висит в `Pending`.
- Сто pod от Airflow одновременно: кластер ждет свободного места или autoscaler.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/04-pending-resources/fixed.yaml --ignore-not-found
```
