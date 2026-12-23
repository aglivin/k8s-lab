# 01. Pod

**Goal:** run one container and learn how to inspect it.

1. Create a pod.

```bash
kubectl apply -n lessons -f lessons/01-pod/
kubectl wait -n lessons --for=condition=Ready pod/hello --timeout=90s
kubectl get pod -n lessons hello -o wide
```

```text
pod/hello created
pod/hello condition met
NAME    READY   STATUS    RESTARTS   AGE   IP           NODE
hello   1/1     Running   0          5s    10.244.2.5   k8s-lab-worker2
```

2. Open the site inside the pod. The first command keeps the terminal busy.

```bash
kubectl port-forward -n lessons pod/hello 8081:80
```

In a second terminal:

```bash
curl -s http://localhost:8081 | grep title
```

```text
<title>Welcome to nginx!</title>
```

Stop `port-forward` with Ctrl+C.

3. Look at the logs and events, and run a command in the container.

```bash
kubectl logs -n lessons hello | tail -3
kubectl describe pod -n lessons hello | tail -8
kubectl exec -n lessons hello -- hostname
```

```text
127.0.0.1 - - [23/Dec/2026:10:05:51 +0000] "GET / HTTP/1.1" 200 615 "-" "curl/8.7.1" "-"
Events:
  Type    Reason     Age   From               Message
  Normal  Scheduled  9s    default-scheduler  Successfully assigned lessons/hello to k8s-lab-worker2
  Normal  Pulling    9s    kubelet            spec.containers{web}: Pulling image "nginx:1.29.0-alpine"
  Normal  Pulled     4s    kubelet            spec.containers{web}: Successfully pulled image "nginx:1.29.0-alpine" in 5.384s
  Normal  Started    4s    kubelet            spec.containers{web}: Container started
hello
```

4. Delete the pod and check whether it comes back.

```bash
kubectl delete -n lessons -f lessons/01-pod/
kubectl get pods -n lessons
```

```text
pod "hello" deleted from lessons namespace
No resources found in lessons namespace.
```

**Question:** why did the pod not come back? What should bring it back?

**Cleanup:** `kubectl delete -n lessons -f lessons/01-pod/ --ignore-not-found`
