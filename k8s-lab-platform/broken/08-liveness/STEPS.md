# Failure 08: restarts during a slow startup

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/08-liveness/broken.yaml
kubectl get pod -n lessons b08-slow
```

Symptom (wait 45 seconds):

```text
NAME       READY   STATUS             RESTARTS     AGE
b08-slow   0/1     CrashLoopBackOff   3 (7s ago)   45s
```

STATUS can also be `Running`. The key sign: `RESTARTS` grows.

## Hints

1. The application does not crash by itself. Who kills it?
2. Read the events.
3. How many seconds does it need to start? How long does the probe wait?

<details>
<summary>Answer</summary>

### How to diagnose

```bash
kubectl describe pod -n lessons b08-slow | tail -8
kubectl logs -n lessons b08-slow --previous
```

```text
Warning  Unhealthy  kubelet  Liveness probe failed: cat: can't open '/tmp/ok': No such file or directory
Normal   Killing    kubelet  Container app failed liveness probe, will be restarted

warming up for 20 seconds
```

There is no `started` in the logs: the application did not live that long.

### Why

Startup takes 20 seconds. The liveness probe checks every 3 seconds and gives up after 2 failures. The kubelet kills the container at about the 6th second.

### Fix

A `startupProbe` gives the application time to start. The liveness probe begins after it.

```bash
kubectl delete -n lessons -f broken/08-liveness/broken.yaml
kubectl apply -n lessons -f broken/08-liveness/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b08-slow --timeout=60s
kubectl get pod -n lessons b08-slow
```

```text
pod/b08-slow condition met
NAME       READY   STATUS    RESTARTS   AGE
b08-slow   1/1     Running   0          37s
```

### Where a data engineer meets this

- JVM services (Kafka, Trino, Spark History Server) take a long time to start.
- A heavy query slows down the liveness response, and the pod is killed in the middle of the work.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/08-liveness/fixed.yaml --ignore-not-found
```
