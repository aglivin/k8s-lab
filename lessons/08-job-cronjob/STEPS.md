# 08. Job и CronJob

**Цель:** запускать задачи, которые должны закончиться, как batch job.

1. Создай Job и CronJob.

```bash
kubectl apply -n lessons -f lessons/08-job-cronjob/
kubectl wait -n lessons --for=condition=complete job/sum-numbers --timeout=90s
kubectl logs -n lessons job/sum-numbers
kubectl get jobs,pods -n lessons
```

```text
job.batch/sum-numbers condition met
total: 500500
NAME                    STATUS     COMPLETIONS   DURATION   AGE
job.batch/sum-numbers   Complete   1/1           3s         3s
NAME                    READY   STATUS      RESTARTS   AGE
pod/sum-numbers-jfjqx   0/1     Completed   0          3s
```

2. Подожди одну минуту.

```bash
kubectl get cronjob,jobs,pods -n lessons
```

```text
NAME                 SCHEDULE    TIMEZONE   SUSPEND   ACTIVE   LAST SCHEDULE   AGE
cronjob.batch/tick   * * * * *   <none>     False     0        51s             73s
NAME                      STATUS     COMPLETIONS   DURATION   AGE
job.batch/sum-numbers     Complete   1/1           3s         73s
job.batch/tick-29967007   Complete   1/1           3s         51s
```

CronJob создает Job, Job создает pod.

3. Запусти CronJob вручную, как "Run now".

```bash
kubectl create job -n lessons manual-run --from=cronjob/tick
kubectl wait -n lessons --for=condition=complete job/manual-run --timeout=90s
kubectl logs -n lessons job/manual-run
```

```text
job.batch/manual-run created
job.batch/manual-run condition met
Wed Dec 23 10:07:52 UTC 2026
```

**Вопрос:** что делает `concurrencyPolicy: Forbid`, если прошлый запуск еще идет?

**Уборка:**

```bash
kubectl delete -n lessons -f lessons/08-job-cronjob/
kubectl delete job -n lessons manual-run --ignore-not-found
```
