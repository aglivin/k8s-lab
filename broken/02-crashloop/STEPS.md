# Поломка 02: pod постоянно перезапускается

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/02-crashloop/broken.yaml
kubectl get pod -n lessons b02-crash
```

Симптом (подожди 45 секунд):

```text
NAME        READY   STATUS   RESTARTS      AGE
b02-crash   0/1     Error    3 (33s ago)   45s
```

Через пару минут паузы растут, и ты чаще видишь:

```text
b02-crash   0/1     CrashLoopBackOff   4 (78s ago)   2m55s
```

## Подсказки

1. Образ скачался, контейнер стартовал и сам вышел.
2. Причину пишет само приложение.
3. Нужны логи прошлого запуска.

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl logs -n lessons b02-crash --previous
kubectl describe pod -n lessons b02-crash | grep -A5 'Last State'
```

```text
starting loader
ERROR: DB_HOST is not set
    Last State:     Terminated
      Reason:       Error
      Exit Code:    1
```

Иногда `--previous` отвечает `unable to retrieve container logs`. Тогда убери `--previous` или повтори.

### Почему

Приложению не хватает переменной `DB_HOST`. Оно выходит с кодом 1. Kubernetes перезапускает его снова и снова. `CrashLoopBackOff` это пауза между попытками, а не причина.

### Исправление

`env` у живого pod менять нельзя. Удали pod и создай заново.

```bash
kubectl delete -n lessons -f broken/02-crashloop/broken.yaml
kubectl apply -n lessons -f broken/02-crashloop/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b02-crash --timeout=60s
kubectl logs -n lessons b02-crash
```

```text
pod/b02-crash condition met
starting loader
connected to postgres.shop.svc.cluster.local
```

### Где встретит data engineer

- Task pod в Airflow без connection или переменной окружения.
- Spark driver падает на старте из-за неверного конфига.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/02-crashloop/fixed.yaml --ignore-not-found
```
