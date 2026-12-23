# Failure 01: the pod does not start

## Task: find the cause yourself

```bash
kubectl apply -n lessons -f broken/01-image-pull/broken.yaml
kubectl get pod -n lessons b01-image
```

Symptom (wait 30 seconds):

```text
NAME        READY   STATUS         RESTARTS   AGE
b01-image   0/1     ErrImagePull   0          30s
```

STATUS alternates between `ErrImagePull` and `ImagePullBackOff`.

## Hints

1. The container never started, so there are no logs.
2. Read the pod events at the bottom of `describe`.
3. Read the image name letter by letter.

<details>
<summary>Answer</summary>

### How to diagnose

```bash
kubectl describe pod -n lessons b01-image | tail -8
```

```text
Warning  Failed   kubelet  Failed to pull image "nginx:1.29.0-alpin": ... docker.io/library/nginx:1.29.0-alpin: not found
Warning  Failed   kubelet  Error: ErrImagePull
Normal   BackOff  kubelet  Back-off pulling image "nginx:1.29.0-alpin"
Warning  Failed   kubelet  Error: ImagePullBackOff
```

### Why

The tag has a typo: `alpin` instead of `alpine`. The kubelet did not find the image. It retries with a growing delay (`BackOff`).

### Fix

```bash
kubectl apply -n lessons -f broken/01-image-pull/fixed.yaml
kubectl wait -n lessons --for=condition=Ready pod/b01-image --timeout=60s
kubectl get pod -n lessons b01-image
```

```text
pod/b01-image configured
pod/b01-image condition met
NAME        READY   STATUS    RESTARTS   AGE
b01-image   1/1     Running   0          30s
```

You can change the `image` field on a live pod.

### Where a data engineer meets this

- Airflow starts a pod for each dbt model. CI did not push the image with the new tag: all tasks hang.
- No access to a private registry: the same error, but the message says `unauthorized`.

</details>

## Cleanup

```bash
kubectl delete -n lessons -f broken/01-image-pull/fixed.yaml --ignore-not-found
```
