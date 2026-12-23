# Kubernetes lessons

Run this once before the first lesson:

```bash
kubectl config use-context kind-k8s-lab
cd k8s-lab-platform
```

- Type all commands from the `k8s-lab-platform` folder.
- All lesson resources live in the `lessons` namespace.
- Go in order. Each folder has a `STEPS.md`.
- Your pod names, IPs and ages will differ. This is normal.
- Remove all lesson resources: `make lesson-clean`.

| Lesson | One new idea |
|---|---|
| 01-pod | Pod: the smallest unit you can run |
| 02-deployment | Replicas, self-healing, rolling update, rollback |
| 03-service | One address for many pods |
| 04-ingress | HTTP entry into the cluster |
| 05-config-secret | Settings and passwords kept outside the image |
| 06-storage | Data outlives the pod |
| 07-resources-hpa | Limits and autoscaling |
| 08-job-cronjob | Tasks that finish |

Then move on to `broken/`: it has ten failures to fix.
