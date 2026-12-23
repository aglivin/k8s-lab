# 07. Requests, limits и HPA

**Цель:** увидеть, как кластер сам добавляет копии под нагрузкой.

`requests` это гарантия для планировщика. `limits` это потолок. HPA считает CPU в процентах от `requests`.

1. Создай приложение и HPA. Подожди около минуты.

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

Если видишь `cpu: <unknown>`, подожди 30 секунд.

2. Дай нагрузку и наблюдай.

```bash
kubectl apply -n lessons -f lessons/07-resources-hpa/03-load.yaml
kubectl get hpa -n lessons -w
```

```text
web   Deployment/web   cpu: 0%/50%     1     5     1
web   Deployment/web   cpu: 325%/50%   1     5     1
web   Deployment/web   cpu: 425%/50%   1     5     5
```

Пять копий появились примерно через 30 секунд. Выйди из `-w` клавишами Ctrl+C.

3. Посмотри результат и причину.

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

Ранние `Warning FailedGetResourceMetric` нормальны: метрик еще не было.

4. Убери нагрузку. Копии уменьшатся примерно через 2 минуты.

```bash
kubectl delete pod -n lessons load
kubectl get hpa -n lessons -w
```

```text
web   Deployment/web   cpu: 374%/50%   1     5     5
web   Deployment/web   cpu: 8%/50%     1     5     5
web   Deployment/web   cpu: 0%/50%     1     5     1
```

HPA ждет 60 секунд перед уменьшением (`stabilizationWindowSeconds`). По умолчанию 300.

**Вопрос:** что будет с HPA, если убрать `requests.cpu` из Deployment?

**Уборка:** `kubectl delete -n lessons -f lessons/07-resources-hpa/ --ignore-not-found`
