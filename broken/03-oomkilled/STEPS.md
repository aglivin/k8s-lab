# Поломка 03: контейнер убит

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/03-oomkilled/broken.yaml
kubectl get pod -n lessons b03-oom
```

Симптом (подожди 30 секунд):

```text
NAME      READY   STATUS      RESTARTS      AGE
b03-oom   0/1     OOMKilled   2 (29s ago)   30s
```

## Подсказки

1. Логи почти пустые: процесс не успел ничего сказать.
2. Смотри `Last State` и `Exit Code`.
3. Сравни объем данных и `limits.memory`.

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl describe pod -n lessons b03-oom | grep -A6 'Last State'
```

```text
    Last State:     Terminated
      Reason:       OOMKilled
      Exit Code:    137
```

137 = 128 + 9. Сигнал 9 это `SIGKILL`.

### Почему

Программа грузит 60 MB в память. Лимит 32Mi. Ядро Linux убивает процесс при превышении лимита.

### Исправление

Подними лимит или обрабатывай данные частями. Здесь мы подняли лимит.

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

`done` появляется через пару секунд. Если его нет, повтори `logs`.

### Где встретит data engineer

- Spark executor: `OOMKilled`, exit 137, stage повторяется. Память вне heap тоже считается (`memoryOverhead`).
- `pandas` читает большой файл целиком в pod Airflow.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/03-oomkilled/fixed.yaml --ignore-not-found
```
