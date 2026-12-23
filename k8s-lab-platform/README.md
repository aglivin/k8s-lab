# k8s-lab-platform

Cluster and shared services: kind, Terraform, Traefik, metrics-server, Kafka.

```bash
make up
make status
make down
```

| Folder | Content |
|---|---|
| `terraform/` | `00-basics` (no cluster needed), `01-cluster`, `02-platform`, hands-on in [STEPS.md](terraform/STEPS.md) |
| `kafka/` | one KRaft broker, topic `shop.orders.v1` |
| `lessons/` | [eight Kubernetes lessons](lessons/README.md) |
| `broken/` | [ten broken cases](broken/README.md), checked by `make check-broken` |
