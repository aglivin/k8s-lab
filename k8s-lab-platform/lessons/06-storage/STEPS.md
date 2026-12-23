# 06. StatefulSet и PVC

**Цель:** сохранить данные после удаления pod.

PVC это заявка на диск. PV это сам диск. StatefulSet дает pod постоянное имя и свой PVC.

1. Создай ресурсы.

```bash
kubectl apply -n lessons -f lessons/06-storage/
kubectl rollout status -n lessons statefulset/store
kubectl get sts,pod,pvc -n lessons
kubectl get pv
```

```text
statefulset.apps/store   1/1     5s
pod/store-0              1/1     Running   0          5s
NAME                                 STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS
persistentvolumeclaim/data-store-0   Bound    pvc-ae3e8e96-f3f2-48c3-b101-4cc8e27a85bd   100Mi      RWO            standard
```

`get pv` покажет и диск Kafka. Не трогай его.

2. Запиши файл, удали pod, прочитай файл.

```bash
kubectl exec -n lessons store-0 -- sh -c 'echo important-data > /data/file.txt'
kubectl delete pod -n lessons store-0
kubectl wait -n lessons --for=condition=Ready pod/store-0 --timeout=90s
kubectl exec -n lessons store-0 -- cat /data/file.txt
```

```text
pod "store-0" deleted from lessons namespace
pod/store-0 condition met
important-data
```

Pod новый, имя и диск прежние.

3. Удали StatefulSet и посмотри на PVC.

```bash
kubectl delete -n lessons -f lessons/06-storage/
kubectl get pvc -n lessons
```

```text
NAME           STATUS   VOLUME                                     CAPACITY
data-store-0   Bound    pvc-ae3e8e96-f3f2-48c3-b101-4cc8e27a85bd   100Mi
```

Kubernetes нарочно оставляет диск. Так ты не теряешь базу случайно.

**Вопрос:** что увидит новый StatefulSet `store`, если PVC не удалить?

**Уборка:** `kubectl delete pvc -n lessons data-store-0`
