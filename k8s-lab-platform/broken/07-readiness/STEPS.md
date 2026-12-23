# Поломка 07: Running, но 0/1

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/07-readiness/broken.yaml
kubectl get pods -n lessons
kubectl exec -n lessons b07-web-client -- wget -qO- -T 3 http://b07-web
```

Симптом (подожди 30 секунд):

```text
NAME                       READY   STATUS    RESTARTS   AGE
b07-web-667f75f5db-lv7bf   0/1     Running   0          30s
b07-web-667f75f5db-x6d86   0/1     Running   0          30s
b07-web-client             1/1     Running   0          30s
wget: can't connect to remote host (10.96.74.124): Connection refused
command terminated with exit code 1
```

## Подсказки

1. Процесс жив, перезапусков нет.
2. `0/1` значит: pod не готов принимать трафик.
3. Найди, какой порт проверяет probe.

<details>
<summary>Ответ</summary>

### Как диагностировать

Имя pod возьми из своего вывода.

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

`get endpointslices` показывает IP даже для неготовых pod. Смотри поле `Ready`.

### Почему

Приложение слушает порт 80. Probe стучится в 8080. Service не шлет трафик в неготовые pod.

### Исправление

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

### Где встретит data engineer

- API над данными ждет прогрева кэша или связи с базой.
- При неверной probe rolling update зависает. Старые pod продолжают работать.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/07-readiness/fixed.yaml --ignore-not-found
```
