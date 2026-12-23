# Failure 10: Forbidden

## Task: find the cause yourself

The pod runs `kubectl get pods` as its own ServiceAccount.

```bash
kubectl apply -n lessons -f broken/10-rbac/broken.yaml
kubectl get pod -n lessons b10-lister
```

Symptom (wait 15 seconds):

```text
NAME         READY   STATUS   RESTARTS   AGE
b10-lister   0/1     Error    0          15s
```

## Hints

1. The container ran and exited with an error. Read the logs.
2. Who sends the request to the API?
3. What is it allowed to do?

<details>
<summary>Answer</summary>

### How to diagnose

```bash
kubectl logs -n lessons b10-lister
kubectl auth can-i list pods -n lessons --as=system:serviceaccount:lessons:b10-reader
```

```text
Error from server (Forbidden): pods is forbidden: User "system:serviceaccount:lessons:b10-reader" cannot list resource "pods" in API group "" in the namespace "lessons"
no
```

### Why

A ServiceAccount without permissions can do nothing. You grant permissions with a `Role` (what is allowed) and a `RoleBinding` (to whom).

### Fix

The pod has already finished, so delete it and create it again.

```bash
kubectl delete -n lessons -f broken/10-rbac/broken.yaml
kubectl apply -n lessons -f broken/10-rbac/fixed.yaml
kubectl get pod -n lessons b10-lister
kubectl logs -n lessons b10-lister
kubectl auth can-i list pods -n lessons --as=system:serviceaccount:lessons:b10-reader
```

```text
NAME         READY   STATUS      RESTARTS   AGE
b10-lister   0/1     Completed   0          10s
NAME         READY   STATUS    RESTARTS   AGE
b10-lister   1/1     Running   0          0s
yes
```

Before you run `logs`, wait until STATUS is `Completed`.

### Where a data engineer meets this

- Airflow with KubernetesExecutor cannot create a task pod: `create pods` is missing.
- A Spark driver cannot start executors. The error is `403 Forbidden`.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/10-rbac/fixed.yaml --ignore-not-found
```
