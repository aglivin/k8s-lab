# Failure 05: the container is not created

## Task: find the cause yourself

First create the Secret. The password is not stored in git.

```bash
kubectl create secret generic b05-secret -n lessons --from-literal=password=$(openssl rand -hex 8)
kubectl apply -n lessons -f broken/05-config-error/broken.yaml
kubectl get pod -n lessons b05-config
```

Symptom (wait 15 seconds):

```text
NAME         READY   STATUS                       RESTARTS   AGE
b05-config   0/1     CreateContainerConfigError   0          15s
```

## Hints

1. The image is there, but the container config cannot be built.
2. Read the events.
3. Compare the key name in the YAML and in the Secret.

<details>
<summary>Answer</summary>

### How to diagnose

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

`describe secret` shows the keys, but not the values.

### Why

The pod asks for the `db-password` key. The Secret only has `password`.

### Fix

```bash
kubectl delete -n lessons -f broken/05-config-error/broken.yaml
kubectl apply -n lessons -f broken/05-config-error/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b05-config --timeout=60s
```

```text
pod/b05-config condition met
```

Another way: add the `db-password` key to the Secret.

### Where a data engineer meets this

- A password rotation renamed the key. The nightly dbt job does not start.
- The Secret exists in dev, but nobody created it in prod.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/05-config-error/fixed.yaml --ignore-not-found
kubectl delete secret -n lessons b05-secret
```
