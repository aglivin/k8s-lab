# Failure 04: the pod stays Pending forever

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/04-pending-resources/broken.yaml
kubectl get pod -n lessons b04-big
```

Symptom:

```text
NAME      READY   STATUS    RESTARTS   AGE
b04-big   0/1     Pending   0          10s
```

## Hints

1. `Pending` means the pod has no node yet.
2. The scheduler decides. Read its events.
3. Compare `requests` with `Allocatable` on the node.

<details>
<summary>Answer</summary>

### How to diagnose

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

### Why

The pod asks for 64 CPUs and 100Gi. No node is that large. The third node is the control plane: its `taint` keeps regular pods off it.

The scheduler looks at `requests`, not at the actual load.

### Fix

```bash
kubectl delete -n lessons -f broken/04-pending-resources/broken.yaml
kubectl apply -n lessons -f broken/04-pending-resources/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b04-big --timeout=60s
```

```text
pod/b04-big condition met
```

### Where a data engineer meets this

- A Spark job asks for 50 executors with 16 GB each. Some executors stay `Pending`.
- Airflow starts a hundred pods at once: they wait for free capacity or for the autoscaler.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/04-pending-resources/fixed.yaml --ignore-not-found
```
