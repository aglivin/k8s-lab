# Known limits

This is a lab on one machine. The table shows what is missing and what production would need.

| Limit | Risk | In production |
|---|---|---|
| One replica of Postgres, Kafka and ClickHouse | A lost node stops the service | Managed services, or operators such as CloudNativePG and Strimzi with 3 replicas |
| No backups | A deleted volume is lost data | Scheduled backups and a tested restore |
| No TLS, no login in the shop | Traffic can be read, anyone can order | cert-manager, an identity provider, network policies |
| Secrets come from Terraform state | The state file holds passwords in plain text | A secret manager with External Secrets, encrypted remote state |
| Local Terraform state | Two people cannot work together | Remote state with locking |
| No metrics dashboard and no alerts | Nobody notices a slow consumer | Prometheus, Grafana, an alert on consumer lag |
| Kafka traffic is not encrypted or authenticated | Any pod can read the topic | SASL, ACLs and TLS |
| Schema is checked by a test, not at run time | Broken JSON, a missing `order_id` and an unknown type are rejected. Another missing field gets a default value, for example 0 cents | A schema registry with compatibility rules |
| Images are loaded into kind by hand | No history of what runs | A registry, signed images, GitOps |
| Airflow is not part of the CI run | A broken DAG is found only on a local cluster | A DAG import test and a nightly run |
| Load is tested from the same machine | Latency is lower than over a real network | A load generator outside the cluster |
