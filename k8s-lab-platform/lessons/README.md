# Уроки Kubernetes

Перед первым уроком выполни один раз:

```bash
kubectl config use-context kind-k8s-lab
cd ~/Desktop/Projects/src/k8s-lab/k8s-lab-platform
```

- Набирай все команды из корня репозитория.
- Все учебные ресурсы живут в namespace `lessons`.
- Иди по порядку. В каждой папке есть `STEPS.md`.
- Имена pod, IP и возраст у тебя будут другими. Это нормально.
- Убрать все учебное: `make lesson-clean`.

| Урок | Одна новая идея |
|---|---|
| 01-pod | Pod: минимальная единица запуска |
| 02-deployment | Копии, self-healing, rolling update, rollback |
| 03-service | Один адрес для многих pod |
| 04-ingress | Вход в кластер по HTTP |
| 05-config-secret | Настройки и пароли отдельно от образа |
| 06-storage | Данные переживают pod |
| 07-resources-hpa | Лимиты и автомасштабирование |
| 08-job-cronjob | Задачи, которые заканчиваются |

Потом переходи к `broken/`: там десять поломок.
