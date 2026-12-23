# Поломка 01: pod не запускается

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/01-image-pull/broken.yaml
kubectl get pod -n lessons b01-image
```

Симптом (подожди 30 секунд):

```text
NAME        READY   STATUS         RESTARTS   AGE
b01-image   0/1     ErrImagePull   0          30s
```

STATUS чередуется: `ErrImagePull` и `ImagePullBackOff`.

## Подсказки

1. Контейнер не стартовал, поэтому логов нет.
2. Смотри события pod внизу `describe`.
3. Прочитай имя образа по буквам.

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl describe pod -n lessons b01-image | tail -8
```

```text
Warning  Failed   kubelet  Failed to pull image "nginx:1.29.0-alpin": ... docker.io/library/nginx:1.29.0-alpin: not found
Warning  Failed   kubelet  Error: ErrImagePull
Normal   BackOff  kubelet  Back-off pulling image "nginx:1.29.0-alpin"
Warning  Failed   kubelet  Error: ImagePullBackOff
```

### Почему

В теге опечатка: `alpin` вместо `alpine`. Kubelet не нашел образ. Он повторяет попытки с растущей паузой (`BackOff`).

### Исправление

```bash
kubectl apply -n lessons -f broken/01-image-pull/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b01-image --timeout=60s
kubectl get pod -n lessons b01-image
```

```text
pod/b01-image configured
pod/b01-image condition met
NAME        READY   STATUS    RESTARTS   AGE
b01-image   1/1     Running   0          30s
```

Поле `image` можно менять у живого pod.

### Где встретит data engineer

- Airflow запускает pod на каждую dbt model. CI не запушил образ с новым тегом: все задачи висят.
- Нет доступа к private registry: та же ошибка, но в тексте `unauthorized`.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/01-image-pull/fixed.yaml --ignore-not-found
```
