# k8s-lab-shop

Small shop on the `k8s-lab` cluster: FastAPI + Postgres + outbox relay to Kafka topic `shop.orders.v1`.

```bash
make test
make image
make deploy
make load
```

Open http://shop.localhost:8080. Hands-on: [STEPS.md](STEPS.md), [oltp-lab/STEPS.md](oltp-lab/STEPS.md).

Needs from `k8s-lab-platform`: namespace `shop`, secret `postgres-credentials`, Traefik, metrics-server, Kafka.
