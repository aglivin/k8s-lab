# Поломка 09: диск не выдается

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/09-pvc-pending/broken.yaml
kubectl get pod,pvc -n lessons
```

Симптом:

```text
NAME          READY   STATUS    RESTARTS   AGE
pod/b09-app   0/1     Pending   0          15s

NAME                             STATUS    VOLUME   CAPACITY   ACCESS MODES   STORAGECLASS
persistentvolumeclaim/b09-data   Pending                                      fast-ssd
```

## Подсказки

1. Pod ждет кого-то другого. Кого?
2. Читай события PVC, а не только pod.
3. Какие StorageClass есть в кластере?

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl describe pod -n lessons b09-app | tail -4
kubectl describe pvc -n lessons b09-data | tail -4
kubectl get storageclass
```

```text
Warning  FailedScheduling    default-scheduler            0/3 nodes are available: pod has unbound immediate PersistentVolumeClaims. not found
Warning  ProvisioningFailed  persistentvolume-controller  storageclass.storage.k8s.io "fast-ssd" not found
NAME                 PROVISIONER             RECLAIMPOLICY   VOLUMEBINDINGMODE
standard (default)   rancher.io/local-path   Delete          WaitForFirstConsumer
```

### Почему

StorageClass `fast-ssd` не существует. Диск некому создать.

### Исправление

`storageClassName` у PVC менять нельзя. Удали и создай заново.

```bash
kubectl delete -n lessons -f broken/09-pvc-pending/broken.yaml
kubectl apply -n lessons -f broken/09-pvc-pending/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b09-app --timeout=60s
kubectl get pvc -n lessons
```

```text
pod/b09-app condition met
NAME       STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS
b09-data   Bound    pvc-7a177f3c-86b4-42be-840d-63b1d31cf587   100Mi      RWO            standard
```

### Где встретит data engineer

- Helm chart из AWS (`gp3`) ставят в Azure или локально. Kafka и Postgres не стартуют.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/09-pvc-pending/fixed.yaml --ignore-not-found
```
