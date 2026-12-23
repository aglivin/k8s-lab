# 07. Requests, limits and HPA

**Goal:** see the cluster add replicas by itself under load.

`requests` is what the scheduler guarantees. `limits` is the ceiling. HPA measures CPU as a percentage of `requests`.

1. Create the application and the HPA. Wait about a minute.

```bash
kubectl apply -n lessons -f lessons/07-resources-hpa/01-web.yaml -f lessons/07-resources-hpa/02-hpa.yaml
kubectl rollout status -n lessons deployment/web
kubectl get hpa -n lessons
kubectl top pods -n lessons
```

```text
NAME   REFERENCE        TARGETS       MINPODS   MAXPODS   REPLICAS   AGE
web    Deployment/web   cpu: 0%/50%   1         5         1          46s
NAME                   CPU(cores)   MEMORY(bytes)
web-6fcb854498-v6wm6   0m           2Mi
```

If you see `cpu: <unknown>`, wait 30 seconds.

2. Generate load and watch.

```bash
kubectl apply -n lessons -f lessons/07-resources-hpa/03-load.yaml
kubectl get hpa -n lessons -w
```

```text
web   Deployment/web   cpu: 0%/50%     1     5     1
web   Deployment/web   cpu: 325%/50%   1     5     1
web   Deployment/web   cpu: 425%/50%   1     5     5
```

Five replicas appeared after about 30 seconds. Exit `-w` with Ctrl+C.

3. Look at the result and the reason.

```bash
kubectl get pods -n lessons
kubectl top pods -n lessons
kubectl describe hpa -n lessons web | tail -8
```

```text
NAME                   CPU(cores)   MEMORY(bytes)
load                   685m         7Mi
web-6fcb854498-964ns   75m          15Mi
web-6fcb854498-hm52b   74m          15Mi
web-6fcb854498-tkvln   70m          12Mi
Normal   SuccessfulRescale   93s   horizontal-pod-autoscaler  New size: 5; reason: cpu resource utilization (percentage of request) above target
```

Early `Warning FailedGetResourceMetric` events are normal: there were no metrics yet.

4. Remove the load. The replica count goes down after about 2 minutes.

```bash
kubectl delete pod -n lessons load
kubectl get hpa -n lessons -w
```

```text
web   Deployment/web   cpu: 374%/50%   1     5     5
web   Deployment/web   cpu: 8%/50%     1     5     5
web   Deployment/web   cpu: 0%/50%     1     5     1
```

HPA waits 60 seconds before it scales down (`stabilizationWindowSeconds`). The default is 300.

**Question:** what happens to the HPA if you remove `requests.cpu` from the Deployment?

**Cleanup:** `kubectl delete -n lessons -f lessons/07-resources-hpa/ --ignore-not-found`
