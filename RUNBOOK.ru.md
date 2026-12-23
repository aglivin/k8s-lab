# Runbook

[English](RUNBOOK.md) · [Интерактивная страница](https://aglivin.github.io/k8s-lab/#ru)

Все команды запускай в корневой папке репо.

## Включить

```bash
docker desktop start
make start
```

Всё готово примерно через две минуты. Данные на месте.

## Выключить

```bash
make stop
docker desktop stop
```

## Первая установка

Docker Desktop нужно 20 GB памяти (Settings → Resources).

```bash
brew install kind kubectl helm k9s uv
brew install hashicorp/tap/terraform
make up
```

## Проверить

```bash
kubectl config use-context kind-k8s-lab
make status
make -C k8s-lab-analytics password
```

Хорошо: три nodes в `Ready`, pods в `Running` или `Completed`. Первый пароль для Airflow (`admin`), второй для ClickHouse (`analytics`).

| Приложение | Адрес |
|---|---|
| Магазин | http://shop.localhost:8080 |
| Airflow | http://airflow.localhost:8080 |
| ClickHouse | http://clickhouse.localhost:8080/play |

## Частые задачи

| Задача | Команда |
|---|---|
| Вырасти с 2 до 8 pods под нагрузкой | `make -C k8s-lab-shop load SECONDS_LOAD=90 RATE=120` |
| Открыть Postgres | `make -C k8s-lab-shop psql` |
| Показать события Kafka | `make -C k8s-lab-shop events` |
| Запустить модели dbt | `make -C k8s-lab-analytics dag-run` |
| Показать lag ClickHouse в Kafka | `make -C k8s-lab-analytics lag` |
| Убрать после уроков | `make -C k8s-lab-platform lesson-clean` |

## Что-то сломалось

```bash
kubectl get pods -A
kubectl -n NAMESPACE describe pod POD
kubectl -n NAMESPACE logs POD --previous
```

| Видишь | Сделай |
|---|---|
| `Cannot connect to the Docker daemon` | `docker desktop start` |
| Страницы не открываются сразу после старта | подожди две минуты, потом `make status` |
| `OOMKilled`, код 137 | подними limit памяти у pod |
| `Pending` | проверь память Docker, уменьши requests |
| `ImagePullBackOff` у image лаборатории | `make -C k8s-lab-shop image`, `make -C k8s-lab-analytics images` |

## Начать с нуля

Это удалит все данные лаборатории. Код останется.

```bash
make -C k8s-lab-platform down
make up
```
