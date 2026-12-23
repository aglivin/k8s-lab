# 02. Deployment

**Goal:** keep the number of replicas you want and update them without downtime.

1. Create three replicas.

```bash
kubectl apply -n lessons -f lessons/02-deployment/
kubectl rollout status -n lessons deployment/whoami
kubectl get deploy,rs,pods -n lessons
```

```text
deployment "whoami" successfully rolled out
NAME                     READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/whoami   3/3     3            3           4s
NAME                                DESIRED   CURRENT   READY   AGE
replicaset.apps/whoami-6c865b4b9b   3         3         3       4s
NAME                          READY   STATUS    RESTARTS   AGE
pod/whoami-6c865b4b9b-7l57s   1/1     Running   0          4s
pod/whoami-6c865b4b9b-dtt2f   1/1     Running   0          4s
pod/whoami-6c865b4b9b-v8kx9   1/1     Running   0          4s
```

2. Self-healing: delete one pod. Use a name from your own output.

```bash
kubectl delete -n lessons pod/whoami-6c865b4b9b-7l57s
kubectl get pods -n lessons
```

```text
NAME                      READY   STATUS    RESTARTS   AGE
whoami-6c865b4b9b-dtt2f   1/1     Running   0          6s
whoami-6c865b4b9b-v8kx9   1/1     Running   0          6s
whoami-6c865b4b9b-vmhz4   1/1     Running   0          2s
```

The Deployment created a replacement at once.

3. Scale.

```bash
kubectl scale -n lessons deployment/whoami --replicas=5
kubectl rollout status -n lessons deployment/whoami
kubectl get pods -n lessons
```

You will see five pods in `Running` status.

4. Rolling update: change the image version.

```bash
kubectl set image -n lessons deployment/whoami whoami=traefik/whoami:v1.11.0
kubectl rollout status -n lessons deployment/whoami
kubectl get rs -n lessons
kubectl rollout history -n lessons deployment/whoami
```

```text
Waiting for deployment "whoami" rollout to finish: 3 out of 5 new replicas have been updated...
deployment "whoami" successfully rolled out
NAME                DESIRED   CURRENT   READY   AGE
whoami-6c865b4b9b   0         0         0       12s
whoami-6df8c6547f   5         5         5       6s
REVISION  CHANGE-CAUSE
1         <none>
2         <none>
```

The new ReplicaSet grows and the old one shrinks.

5. Rollback.

```bash
kubectl rollout undo -n lessons deployment/whoami
kubectl rollout status -n lessons deployment/whoami
kubectl get rs -n lessons -o wide
kubectl rollout history -n lessons deployment/whoami
```

```text
deployment.apps/whoami rolled back
NAME                DESIRED   CURRENT   READY   AGE   CONTAINERS   IMAGES
whoami-6c865b4b9b   5         5         5       13s   whoami       traefik/whoami:v1.10.4
whoami-6df8c6547f   0         0         0       7s    whoami       traefik/whoami:v1.11.0
REVISION  CHANGE-CAUSE
2         <none>
3         <none>
```

`undo` also prints a Warning about `kubectl apply`. The reason: the cluster now differs from the history of the file. At work, roll back through git.

**Question:** why does Kubernetes keep the old ReplicaSet with zero replicas?

**Cleanup:** `kubectl delete -n lessons -f lessons/02-deployment/`
