# Поломка 06: pod работают, а Service не отвечает

## Задание: найди причину сам

```bash
kubectl apply -n lessons -f broken/06-service-selector/broken.yaml
kubectl get pods -n lessons --show-labels
kubectl exec -n lessons b06-web-client -- wget -qO- -T 3 http://b06-web
```

Симптом (подожди 20 секунд):

```text
NAME                       READY   STATUS    RESTARTS   AGE   LABELS
b06-web-7dd48996b8-52k4t   1/1     Running   0          20s   app=b06-web,pod-template-hash=7dd48996b8
b06-web-7dd48996b8-n9gn2   1/1     Running   0          20s   app=b06-web,pod-template-hash=7dd48996b8
b06-web-client             1/1     Running   0          20s   <none>
wget: can't connect to remote host (10.96.73.170): Connection refused
command terminated with exit code 1
```

## Подсказки

1. Pod здоровы. Проблема между Service и pod.
2. Есть ли у Service endpoints?
3. Сравни `Selector` и labels.

<details>
<summary>Ответ</summary>

### Как диагностировать

```bash
kubectl get endpointslices -n lessons
kubectl describe service -n lessons b06-web
```

```text
NAME            ADDRESSTYPE   PORTS     ENDPOINTS   AGE
b06-web-q9q6r   IPv4          <unset>   <unset>     21s

Selector:                 app=b06-wbe
Endpoints:
```

### Почему

В selector опечатка: `b06-wbe`. Ни один pod не подходит. Kubernetes не считает это ошибкой.

### Исправление

```bash
kubectl apply -n lessons -f broken/06-service-selector/fixed.yaml
kubectl get endpointslices -n lessons
kubectl exec -n lessons b06-web-client -- wget -qO- -T 3 http://b06-web
```

```text
service/b06-web configured
NAME            ADDRESSTYPE   PORTS   ENDPOINTS                  AGE
b06-web-q9q6r   IPv4          80      10.244.2.109,10.244.1.69   26s
Hostname: b06-web-7dd48996b8-n9gn2
```

### Где встретит data engineer

- dbt или Airflow не подключается к Postgres по имени Service, хотя база работает.
- После смены labels в Helm chart мониторинг теряет Spark UI.

</details>

## Уборка

```bash
kubectl delete -n lessons -f broken/06-service-selector/fixed.yaml --ignore-not-found
```
