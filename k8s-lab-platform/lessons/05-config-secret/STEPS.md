# 05. ConfigMap and Secret

**Goal:** keep settings and passwords out of the image and out of git.

1. Create the Secret with a command. The password is not in any file.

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

2. Look at the env variables and the file inside the pod. Your password will be different.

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

3. Check how secret a Secret is.

```bash
kubectl get secret -n lessons db-secret -o yaml
kubectl get secret -n lessons db-secret -o jsonpath='{.data.password}' | base64 -d
```

```text
data:
  password: <base64>
d62e87c403f0de36
```

`base64` is not encryption. You restrict access to Secrets with RBAC.

4. Change the ConfigMap and look at the env variable.

```bash
kubectl patch configmap -n lessons app-config -p '{"data":{"BATCH_SIZE":"900"}}'
kubectl exec -n lessons config-demo -- sh -c 'echo $BATCH_SIZE'
```

```text
configmap/app-config patched
500
```

A container reads env variables only when it starts.

**Question:** what do you need to do so that the pod sees `900`?

**Cleanup:**

```bash
kubectl delete -n lessons -f lessons/05-config-secret/
kubectl delete secret -n lessons db-secret
```
