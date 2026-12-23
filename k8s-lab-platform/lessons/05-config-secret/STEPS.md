# 05. ConfigMap и Secret

**Цель:** держать настройки и пароли вне образа и вне git.

1. Создай Secret командой. Пароля нет ни в одном файле.

```bash
kubectl create secret generic db-secret -n lessons --from-literal=password=$(openssl rand -hex 8)
kubectl apply -n lessons -f lessons/05-config-secret/
kubectl wait -n lessons --for=condition=Ready pod/config-demo --timeout=90s
```

```text
secret/db-secret created
configmap/app-config created
pod/config-demo created
pod/config-demo condition met
```

2. Посмотри env и файл внутри pod. Пароль у тебя будет другим.

```bash
kubectl exec -n lessons config-demo -- sh -c 'env | grep -E "APP_ENV|BATCH_SIZE|DB_PASSWORD"'
kubectl exec -n lessons config-demo -- ls /etc/secret
kubectl exec -n lessons config-demo -- cat /etc/secret/password
```

```text
BATCH_SIZE=500
DB_PASSWORD=d62e87c403f0de36
APP_ENV=lab
password
d62e87c403f0de36
```

3. Проверь, насколько секретен Secret.

```bash
kubectl get secret -n lessons db-secret -o yaml
kubectl get secret -n lessons db-secret -o jsonpath='{.data.password}' | base64 -d
```

```text
data:
  password: <base64>
d62e87c403f0de36
```

`base64` это не шифрование. Доступ к Secret ограничивают через RBAC.

4. Поменяй ConfigMap и посмотри env.

```bash
kubectl patch configmap -n lessons app-config -p '{"data":{"BATCH_SIZE":"900"}}'
kubectl exec -n lessons config-demo -- sh -c 'echo $BATCH_SIZE'
```

```text
configmap/app-config patched
500
```

Env читается только при старте контейнера.

**Вопрос:** что надо сделать, чтобы pod увидел `900`?

**Уборка:**

```bash
kubectl delete -n lessons -f lessons/05-config-secret/
kubectl delete secret -n lessons db-secret
```
