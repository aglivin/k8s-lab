# Failure 02: the pod keeps restarting

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/02-crashloop/broken.yaml
kubectl get pod -n lessons b02-crash
```

Symptom (wait 45 seconds):

```text
NAME        READY   STATUS   RESTARTS      AGE
b02-crash   0/1     Error    3 (33s ago)   45s
```

After a couple of minutes the delays grow, and you more often see:

```text
b02-crash   0/1     CrashLoopBackOff   4 (78s ago)   2m55s
```

## Hints

1. The image was pulled, the container started and exited by itself.
2. The application writes the reason itself.
3. You need the logs of the previous run.

<details>
<summary>Answer</summary>

### How to diagnose

```bash
kubectl logs -n lessons b02-crash --previous
kubectl describe pod -n lessons b02-crash | grep -A5 'Last State'
```

```text
starting loader
ERROR: DB_HOST is not set
    Last State:     Terminated
      Reason:       Error
      Exit Code:    1
```

Sometimes `--previous` answers `unable to retrieve container logs`. Then drop `--previous` or run it again.

### Why

The application needs the `DB_HOST` variable. It exits with code 1. Kubernetes restarts it again and again. `CrashLoopBackOff` is the pause between attempts, not the cause.

### Fix

You cannot change `env` on a live pod. Delete the pod and create it again.

```bash
kubectl delete -n lessons -f broken/02-crashloop/broken.yaml
kubectl apply -n lessons -f broken/02-crashloop/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b02-crash --timeout=60s
kubectl logs -n lessons b02-crash
```

```text
pod/b02-crash condition met
starting loader
connected to postgres.shop.svc.cluster.local
```

### Where a data engineer meets this

- An Airflow task pod without a connection or an environment variable.
- A Spark driver fails at startup because of a wrong config.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/02-crashloop/fixed.yaml --ignore-not-found
```
