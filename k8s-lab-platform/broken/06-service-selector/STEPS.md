# Failure 06: pods run, but the Service does not answer

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/06-service-selector/broken.yaml
kubectl get pods -n lessons --show-labels
kubectl exec -n lessons b06-web-client -- wget -qO- -T 3 http://b06-web
```

Symptom (wait 20 seconds):

```text
NAME                       READY   STATUS    RESTARTS   AGE   LABELS
b06-web-7dd48996b8-52k4t   1/1     Running   0          20s   app=b06-web,pod-template-hash=7dd48996b8
b06-web-7dd48996b8-n9gn2   1/1     Running   0          20s   app=b06-web,pod-template-hash=7dd48996b8
b06-web-client             1/1     Running   0          20s   <none>
wget: can't connect to remote host (10.96.73.170): Connection refused
command terminated with exit code 1
```

## Hints

1. The pods are healthy. The problem is between the Service and the pods.
2. Does the Service have endpoints?
3. Compare `Selector` with the labels.

<details>
<summary>Answer</summary>

### How to diagnose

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

### Why

The selector has a typo: `b06-wbe`. No pod matches it. Kubernetes does not treat this as an error.

### Fix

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

### Where a data engineer meets this

- dbt or Airflow cannot connect to Postgres by the Service name, although the database is up.
- After a label change in a Helm chart, monitoring loses the Spark UI.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/06-service-selector/fixed.yaml --ignore-not-found
```
