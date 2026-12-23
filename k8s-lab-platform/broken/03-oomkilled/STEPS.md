# Failure 03: the container is killed

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/03-oomkilled/broken.yaml
kubectl get pod -n lessons b03-oom
```

Symptom (wait 30 seconds):

```text
NAME      READY   STATUS      RESTARTS      AGE
b03-oom   0/1     OOMKilled   2 (29s ago)   30s
```

## Hints

1. The logs are almost empty: the process had no time to say anything.
2. Look at `Last State` and `Exit Code`.
3. Compare the data size with `limits.memory`.

<details>
<summary>Answer</summary>

### How to diagnose

```bash
kubectl describe pod -n lessons b03-oom | grep -A6 'Last State'
```

```text
    Last State:     Terminated
      Reason:       OOMKilled
      Exit Code:    137
```

137 = 128 + 9. Signal 9 is `SIGKILL`.

### Why

The program loads 60 MB into memory. The limit is 32Mi. The Linux kernel kills a process that exceeds the limit.

### Fix

Raise the limit or process the data in chunks. Here we raised the limit.

```bash
kubectl delete -n lessons -f broken/03-oomkilled/broken.yaml
kubectl apply -n lessons -f broken/03-oomkilled/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b03-oom --timeout=60s
kubectl logs -n lessons b03-oom
```

```text
pod/b03-oom condition met
loading 60 MB into memory
done
```

`done` appears after a couple of seconds. If it is not there, run `logs` again.

### Where a data engineer meets this

- Spark executor: `OOMKilled`, exit 137, the stage is retried. Off-heap memory also counts (`memoryOverhead`).
- `pandas` reads a whole large file in an Airflow pod.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/03-oomkilled/fixed.yaml --ignore-not-found
```
