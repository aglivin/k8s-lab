# Failure 07: Running, but 0/1

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/07-readiness/broken.yaml
kubectl get pods -n lessons
kubectl exec -n lessons b07-web-client -- wget -qO- -T 3 http://b07-web
```

Symptom (wait 30 seconds):

```text
NAME                       READY   STATUS    RESTARTS   AGE
b07-web-667f75f5db-lv7bf   0/1     Running   0          30s
b07-web-667f75f5db-x6d86   0/1     Running   0          30s
b07-web-client             1/1     Running   0          30s
wget: can't connect to remote host (10.96.74.124): Connection refused
command terminated with exit code 1
```

## Hints

1. The process is alive and there are no restarts.
2. `0/1` means the pod is not ready to receive traffic.
3. Find which port the probe checks.

<details>
<summary>Answer</summary>

### How to diagnose

Take the pod name from your own output.

```bash
kubectl describe pod -n lessons b07-web-667f75f5db-lv7bf | tail -5
kubectl describe endpointslice -n lessons -l kubernetes.io/service-name=b07-web | grep -E 'Addresses|Ready'
```

```text
Warning  Unhealthy  kubelet  Readiness probe failed: Get "http://10.244.2.111:8080/health": dial tcp 10.244.2.111:8080: connect: connection refused

  - Addresses:  10.244.2.138
      Ready:    false
  - Addresses:  10.244.1.86
      Ready:    false
```

`get endpointslices` shows IPs even for pods that are not ready. Look at the `Ready` field.

### Why

The application listens on port 80. The probe calls port 8080. The Service sends no traffic to pods that are not ready.

### Fix

```bash
kubectl apply -n lessons -f broken/07-readiness/fixed.yaml
kubectl rollout status -n lessons deployment/b07-web
kubectl get pods -n lessons
kubectl exec -n lessons b07-web-client -- wget -qO- -T 3 http://b07-web
```

```text
deployment "b07-web" successfully rolled out
b07-web-5fb89b5c98-kn7fz   1/1     Running   0          4s
b07-web-5fb89b5c98-pbkk8   1/1     Running   0          3s
Hostname: b07-web-5fb89b5c98-kn7fz
```

### Where a data engineer meets this

- A data API waits for a cache warm-up or a database connection.
- With a wrong probe, a rolling update gets stuck. The old pods keep working.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/07-readiness/fixed.yaml --ignore-not-found
```
