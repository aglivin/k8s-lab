# Terraform: руками, шаг за шагом

Terraform сравнивает три вещи: код, state и реальность. `plan` показывает разницу. `apply` её устраняет.

| Слово | Смысл |
|---|---|
| provider | плагин, который говорит с API (Azure, Databricks, Kubernetes) |
| resource | объект, которым управляет Terraform |
| state | память Terraform: какие объекты он создал |
| drift | кто-то изменил реальность мимо кода |

## Часть 1. Без облака

Terraform создаёт два текстовых файла. Открой `00-basics/main.tf` и прочитай его.

```bash
cd terraform/00-basics
terraform init
terraform plan
```

Ожидай: `Plan: 3 to add, 0 to change, 0 to destroy.`

```bash
terraform apply
cat out/api.txt
terraform plan
```

Напиши `yes`. Второй `plan` покажет `No changes`. Это idempotency: повтор ничего не меняет.

### State

```bash
terraform state list
terraform state show 'local_file.config["api"]'
```

State хранит и секреты открытым текстом. Поэтому он не лежит в git. В команде его держат в Azure Storage с блокировкой.

### Drift

```bash
echo broken > out/api.txt
terraform plan
terraform apply
cat out/api.txt
```

Terraform видит чужую правку и возвращает файл к коду. `plan` покажет `Plan: 1 to add`.

### Replace: самое опасное место

```bash
terraform plan -var team=shop
```

Ожидай: `must be replaced`, `forces replacement`, `Plan: 2 to add, 0 to change, 2 to destroy.`
Для файла это безопасно. Для базы данных это потеря данных. Всегда ищи слово `replaced` в plan.

### for_each

```bash
terraform plan -var 'services=["api","worker","relay"]'
```

Ожидай: `Plan: 1 to add`. Старые файлы не меняются.

```bash
terraform destroy
```

## Часть 2. Кластер

Прочитай `01-cluster/main.tf`. Он создаёт один control plane и два worker. Порт 8080 на Mac ведёт на порт 30080 в кластере.

```bash
cd ../01-cluster
terraform plan
terraform output
```

Ожидай: `No changes` и `context = "kind-k8s-lab"`.

## Часть 3. Платформа

Прочитай `02-platform`: `namespaces.tf`, `credentials.tf`, `helm.tf`.

Сделай drift в живом кластере:

```bash
cd ../02-platform
kubectl --context kind-k8s-lab label ns lessons managed-by=me --overwrite
terraform plan
terraform apply
```

Ожидай: `"managed-by" = "me" -> "terraform"` и `Plan: 0 to add, 1 to change, 0 to destroy.`

## Вопросы себе

1. Почему кластер и платформа лежат в разных папках?
2. Что случится, если удалить файл state и запустить `apply`?
3. Чем `apply` в Terraform похож на `kubectl apply`, а чем нет?

<details><summary>Ответы</summary>

1. У них разная жизнь. Provider `kubernetes` требует готовый кластер. Ошибка в платформе не заденет кластер.
2. Terraform забудет свои объекты и захочет создать их снова. Получишь ошибку `already exists`.
3. Оба сравнивают желаемое с реальным. Terraform делает это только при запуске. Kubernetes делает это постоянно.

</details>
