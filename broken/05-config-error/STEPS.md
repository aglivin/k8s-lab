# Поломка 05: контейнер не создается

## Задание: найди причину сам

Сначала создай Secret. Пароль не хранится в git.

```bash
kubectl create secret generic b05-secret -n lessons --from-literal=password=$(openssl rand -hex 8)
kubectl apply -n lessons -f broken/05-config-error/broken.yaml
kubectl get pod -n lessons b05-config
```

Симптом (подожди 15 секунд):

```text
NAME         READY   STATUS                       RESTARTS   AGE
b05-config   0/1     CreateContainerConfigError   0          15s
```

## Подсказки

1. Образ есть, но настройки контейнера собрать нельзя.
2. Читай события.
3. Сравни имя ключа в YAML и в Secret.

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl describe pod -n lessons b05-config | tail -5
kubectl describe secret -n lessons b05-secret
```

```text
Warning  Failed  kubelet  Error: couldn't find key db-password in Secret lessons/b05-secret

Type:  Opaque
Data
====
password:  16 bytes
```

`describe secret` показывает ключи, но не значения.

### Почему

Pod просит ключ `db-password`. В Secret есть только `password`.

### Исправление

```bash
kubectl delete -n lessons -f broken/05-config-error/broken.yaml
kubectl apply -n lessons -f broken/05-config-error/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b05-config --timeout=60s
```

```text
pod/b05-config condition met
```

Другой путь: добавить ключ `db-password` в Secret.

### Где встретит data engineer

- Ротация паролей переименовала ключ. Ночной dbt job не стартует.
- Secret есть в dev, но его забыли создать в prod.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/05-config-error/fixed.yaml --ignore-not-found
kubectl delete secret -n lessons b05-secret
```
