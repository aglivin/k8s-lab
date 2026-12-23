# Postgres и ClickHouse: один вопрос, две базы

Postgres хранит строки целиком: это row store. ClickHouse хранит каждую колонку отдельно: это column store.

## 1. Живые данные магазина

Этот запрос только читает базу магазина:

```bash
kubectl --context kind-k8s-lab -n shop exec -i postgres-0 -- \
  sh -c 'PGOPTIONS="-c default_transaction_read_only=on" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < compare/shop_postgres.sql
clickhouse/ch.sh < compare/shop_clickhouse.sql
```

Первая команда печатает план запроса. Удали строку `EXPLAIN` в файле, и увидишь сам ответ. Ответы равны:

| country | Оплачены | Revenue, cents |
|---|---|---|
| AT | 1000 | 6988990 |
| CH | 1034 | 7483000 |
| DE | 989 | 6967190 |
| HU | 977 | 7076000 |

Postgres ответил за 2 ms. На 5000 заказах разницы нет: отдельная аналитическая база здесь не нужна.

## 2. Пять миллионов строк

```bash
make compare
```

Скрипт делает три вещи:

1. Создаёт 5 миллионов строк в ClickHouse, таблица `compare.orders_5m`.
2. Копирует их в отдельный временный pod `compare-postgres`. Базу магазина он не трогает.
3. Запускает каждый запрос три раза и показывает третий.

```
question     engine      time_ms  rows_read  bytes_read
03_one_key   postgres    558.75   4999999    861.69 MiB
03_one_key   clickhouse  84       5000000    28.61 MiB
04_two_keys  postgres    521.86   4999999    861.69 MiB
04_two_keys  clickhouse  328      5000000    33.38 MiB
05_lookup    postgres    0.07     1          56.00 KiB
05_lookup    clickhouse  52       5000000    38.46 MiB

size on disk: postgres 969 MB, clickhouse 343.50 MiB
```

## 3. Как это читать

**Сумма по стране (`03_one_key`).** Обе базы прочитали все строки. Postgres прочитал 862 MiB: все 15 колонок. ClickHouse прочитал 29 MiB: только 3 колонки. Он ответил в 6,7 раза быстрее.

**Сумма по стране и категории (`04_two_keys`).** ClickHouse читает почти столько же, но отвечает только в 1,6 раза быстрее. Время уходит на группировку по двум текстовым ключам, а не на чтение.

**Один заказ (`05_lookup`).** Postgres нашёл строку по index за 0,07 ms. ClickHouse прочитал всю колонку `order_id` и потратил 52 ms. Таблица отсортирована по `created_at`, поэтому быстрый поиск по `order_id` невозможен.

| Вопрос | База | Почему |
|---|---|---|
| Покажи один заказ | Postgres | index ведёт сразу к строке |
| Измени статус заказа | Postgres | transaction меняет одну строку |
| Посчитай revenue за год | ClickHouse | читает только нужные колонки |

Поэтому магазин пишет в Postgres, а аналитика читает ClickHouse. Kafka соединяет их.

## 4. Условия замера

- Время примерное. Повтор даёт другие цифры, порядок остаётся.
- ClickHouse использует 2 threads. Postgres использует 3 процесса.
- `rows_read` у Postgres меньше на 1: план округляет среднее по процессам.
- `bytes_read` у ClickHouse это размер после распаковки. У Postgres это pages по 8 KiB, из памяти и с диска.
- Для ClickHouse я выключил `use_query_condition_cache`. Иначе повторный запрос пропускает блоки, и сравнение нечестное.

## 5. Убери за собой

```bash
make compare-clean
```
