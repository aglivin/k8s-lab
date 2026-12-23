# 03. Service

**Цель:** дать многим pod один постоянный адрес.

1. Создай Deployment, Service и pod-клиент.

```bash
kubectl apply -n lessons -f lessons/03-service/
kubectl rollout status -n lessons deployment/whoami
kubectl wait -n lessons --for=condition=Ready pod/client --timeout=90s
kubectl get svc,endpointslices -n lessons
kubectl get pods -n lessons -o wide
```

```text
NAME             TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
service/whoami   ClusterIP   10.96.56.173   <none>        80/TCP    3s
NAME                                          ADDRESSTYPE   PORTS   ENDPOINTS                             AGE
endpointslice.discovery.k8s.io/whoami-jwc2q   IPv4          80      10.244.1.12,10.244.2.15,10.244.2.16   3s
```

`ENDPOINTS` это IP твоих pod.

2. Позови Service по имени.

```bash
kubectl exec -n lessons client -- wget -qO- http://whoami
```

```text
Hostname: whoami-6c865b4b9b-nxvvj
IP: 10.244.1.12
RemoteAddr: 10.244.2.17:47894
GET / HTTP/1.1
Host: whoami
```

3. Позови девять раз.

```bash
kubectl exec -n lessons client -- sh -c 'for i in 1 2 3 4 5 6 7 8 9; do wget -qO- http://whoami | grep Hostname; done'
```

```text
Hostname: whoami-6c865b4b9b-nxvvj
Hostname: whoami-6c865b4b9b-nxvvj
Hostname: whoami-6c865b4b9b-nxvvj
Hostname: whoami-6c865b4b9b-5vc8v
Hostname: whoami-6c865b4b9b-nxvvj
Hostname: whoami-6c865b4b9b-cv84c
Hostname: whoami-6c865b4b9b-nxvvj
Hostname: whoami-6c865b4b9b-5vc8v
Hostname: whoami-6c865b4b9b-cv84c
```

Service выбирает pod случайно, а не строго по кругу.

4. Посмотри DNS.

```bash
kubectl exec -n lessons client -- nslookup whoami.lessons.svc.cluster.local
```

```text
Name:	whoami.lessons.svc.cluster.local
Address: 10.96.56.173
```

**Вопрос:** какое полное DNS имя у Postgres из namespace `shop`, если Service называется `postgres`?

**Уборка:** `kubectl delete -n lessons -f lessons/03-service/`
