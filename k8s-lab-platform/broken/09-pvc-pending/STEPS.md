# Failure 09: no disk is provisioned

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/09-pvc-pending/broken.yaml
kubectl get pod,pvc -n lessons
```

Symptom:

```text
NAME          READY   STATUS    RESTARTS   AGE
pod/b09-app   0/1     Pending   0          15s

NAME                             STATUS    VOLUME   CAPACITY   ACCESS MODES   STORAGECLASS
persistentvolumeclaim/b09-data   Pending                                      fast-ssd
```

## Hints

1. The pod is waiting for something else. What?
2. Read the PVC events, not only the pod events.
3. Which StorageClasses does the cluster have?

<details>
<summary>Answer</summary>

### How to diagnose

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

### Why

The `fast-ssd` StorageClass does not exist. Nothing can create the disk.

### Fix

You cannot change `storageClassName` on a PVC. Delete it and create it again.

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

### Where a data engineer meets this

- You install a Helm chart made for AWS (`gp3`) on Azure or locally. Kafka and Postgres do not start.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/09-pvc-pending/fixed.yaml --ignore-not-found
```
