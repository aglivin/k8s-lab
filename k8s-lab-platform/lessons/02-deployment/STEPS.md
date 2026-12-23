# 02. Deployment

**Цель:** держать нужное число копий и обновлять их без простоя.

1. Создай три копии.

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

2. Self-healing: удали один pod. Подставь имя из своего вывода.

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

Deployment сразу создал замену.

3. Масштабируй.

```bash
kubectl scale -n lessons deployment/whoami --replicas=5
kubectl rollout status -n lessons deployment/whoami
kubectl get pods -n lessons
```

Ты увидишь пять pod в статусе `Running`.

4. Rolling update: поменяй версию образа.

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

Новый ReplicaSet растет, старый уменьшается.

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

`undo` также печатает Warning про `kubectl apply`. Причина: кластер теперь отличается от истории файла. В работе делай rollback через git.

**Вопрос:** зачем Kubernetes хранит старый ReplicaSet с нулем копий?

**Уборка:** `kubectl delete -n lessons -f lessons/02-deployment/`
