# 06. StatefulSet and PVC

**Goal:** keep data after you delete the pod.

A PVC is a request for a disk. A PV is the disk itself. A StatefulSet gives a pod a stable name and its own PVC.

1. Create the resources.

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

`get pv` also shows the Kafka disk. Do not touch it.

2. Write a file, delete the pod, read the file.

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

The pod is new. The name and the disk are the same.

3. Delete the StatefulSet and look at the PVC.

```bash
kubectl delete -n lessons -f lessons/06-storage/
kubectl get pvc -n lessons
```

```text
NAME           STATUS   VOLUME                                     CAPACITY
data-store-0   Bound    pvc-ae3e8e96-f3f2-48c3-b101-4cc8e27a85bd   100Mi
```

Kubernetes keeps the disk on purpose. This way you do not lose a database by accident.

**Question:** what will a new StatefulSet `store` see if you do not delete the PVC?

**Cleanup:** `kubectl delete pvc -n lessons data-store-0`
