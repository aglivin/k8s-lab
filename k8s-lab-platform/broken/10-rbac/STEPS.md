# Поломка 10: Forbidden

## Задание: найди причину сам

Pod запускает `kubectl get pods` от имени своего ServiceAccount.

```bash
kubectl apply -n lessons -f broken/10-rbac/broken.yaml
kubectl get pod -n lessons b10-lister
```

Симптом (подожди 15 секунд):

```text
NAME         READY   STATUS   RESTARTS   AGE
b10-lister   0/1     Error    0          15s
```

## Подсказки

1. Контейнер отработал и вышел с ошибкой. Читай логи.
2. Кто делает запрос к API?
3. Что ему разрешено?

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl logs -n lessons b10-lister
kubectl auth can-i list pods -n lessons --as=system:serviceaccount:lessons:b10-reader
```

```text
Error from server (Forbidden): pods is forbidden: User "system:serviceaccount:lessons:b10-reader" cannot list resource "pods" in API group "" in the namespace "lessons"
no
```

### Почему

ServiceAccount без прав не может ничего. Права дают `Role` (что можно) и `RoleBinding` (кому).

### Исправление

Pod уже завершен, поэтому удали и создай заново.

```bash
kubectl delete -n lessons -f broken/10-rbac/broken.yaml
kubectl apply -n lessons -f broken/10-rbac/fixed.yaml
kubectl get pod -n lessons b10-lister
kubectl logs -n lessons b10-lister
kubectl auth can-i list pods -n lessons --as=system:serviceaccount:lessons:b10-reader
```

```text
NAME         READY   STATUS      RESTARTS   AGE
b10-lister   0/1     Completed   0          10s
NAME         READY   STATUS    RESTARTS   AGE
b10-lister   1/1     Running   0          0s
yes
```

Перед `logs` подожди, пока STATUS станет `Completed`.

### Где встретит data engineer

- Airflow с KubernetesExecutor не может создать pod задачи: нет `create pods`.
- Spark driver не может запустить executor. Ошибка `403 Forbidden`.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/10-rbac/fixed.yaml --ignore-not-found
```
