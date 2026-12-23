# Поломка 08: перезапуски при медленном старте

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/08-liveness/broken.yaml
kubectl get pod -n lessons b08-slow
```

Симптом (подожди 45 секунд):

```text
NAME       READY   STATUS             RESTARTS     AGE
b08-slow   0/1     CrashLoopBackOff   3 (7s ago)   45s
```

STATUS может быть и `Running`. Главное: растет `RESTARTS`.

## Подсказки

1. Приложение само не падает. Кто его убивает?
2. Читай события.
3. Сколько секунд оно стартует? Сколько ждет probe?

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl describe pod -n lessons b08-slow | tail -8
kubectl logs -n lessons b08-slow --previous
```

```text
Warning  Unhealthy  kubelet  Liveness probe failed: cat: can't open '/tmp/ok': No such file or directory
Normal   Killing    kubelet  Container app failed liveness probe, will be restarted

warming up for 20 seconds
```

В логах нет `started`: приложение не дожило.

### Почему

Старт длится 20 секунд. Liveness проверяет каждые 3 секунды и сдается после 2 неудач. Kubelet убивает контейнер примерно на 6-й секунде.

### Исправление

`startupProbe` дает время на старт. Liveness начинает работать после нее.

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

### Где встретит data engineer

- JVM сервисы (Kafka, Trino, Spark History Server) стартуют долго.
- Тяжелый запрос тормозит ответ на liveness, и pod убивают посреди работы.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/08-liveness/fixed.yaml --ignore-not-found
```
