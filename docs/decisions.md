# Design decisions

Each decision has a price. The last column says when to choose differently.

| Decision | Why | Price | Choose differently when |
|---|---|---|---|
| Postgres for orders, ClickHouse for analytics | On 5 million rows ClickHouse sums by country in 84 ms against 559 ms. Postgres finds one order in 0.07 ms against 52 ms. [Measured](../k8s-lab-analytics/compare/STEPS.md) | Two databases and a stream between them | Data is small. With 5,000 orders Postgres answered in 2 ms |
| Transactional outbox instead of a direct Kafka send | The order and its event are saved together or not at all | A relay to run, and duplicates are possible | Change data capture (Debezium) is already in place |
| At-least-once delivery plus deduplication | Simple and safe: a duplicate has the same `event_id` | Every reader must handle duplicates | Never for money without a deduplication key |
| `customer_id` as the Kafka key | Events of one customer go to one partition. A retry can still change their order, so the marts do not depend on it | One very active customer can load one partition | Order matters per product, not per customer |
| ClickHouse Kafka engine | No extra service to run | Less control than a real stream processor | You need joins or windows on the stream |
| One pod per dbt model | Each model runs, retries and logs on its own | Every pod needs seconds to start | Many tiny models: run them in one pod |
| Terraform for the platform, `kubectl` for the apps | The platform changes rarely, the apps change often | Two tools | Several teams deploy: use GitOps (Argo CD, Flux) |
| kind instead of a cloud cluster | Free, disposable, same API | No cloud load balancer, no node autoscaling | You need to test cloud features |
| One repository with three independent parts | One clone, one CI run | Borders are a rule, not a technical wall | Different teams own the parts |

## Why not a serverless platform

For most company data teams a managed platform such as Databricks or Snowflake is the better choice: nobody has to patch Kafka at night. This lab shows what such a platform does for you: scheduling, scaling, recovery, secrets and networking. Kubernetes pays off when you run your own services next to the data, need to stay independent of one cloud, or must keep data on your own hardware.
