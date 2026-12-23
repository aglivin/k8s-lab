# Testing

[![CI: static checks, tests and the end-to-end run](diagrams/ci.svg)](https://aglivin.github.io/k8s-lab/diagrams/ci.svg)

| Level | What it proves | Command | In CI |
|---|---|---|---|
| Lint | Python style, Terraform format and validity | `make lint` | yes |
| Manifests | YAML matches the Kubernetes schemas | `kubeconform`, see [ci.yml](../.github/workflows/ci.yml) | yes |
| Secrets | No secret in the full git history | `gitleaks`, see [ci.yml](../.github/workflows/ci.yml) | yes |
| Docs | Links inside the repository work, diagram boxes point to existing code, SVG files match their specs | `make test-docs` | yes |
| Shop | Locks, idempotency, outbox, event contract, on a real Postgres in Docker | `make test-shop` | yes |
| Broken cases | Each of the 10 cases fails as described and heals | `make -C k8s-lab-platform check-broken` | yes |
| Load | The shop answers without errors | `make -C k8s-lab-shop load` | yes, 20 orders per second |
| Ingestion | Duplicates count once, bad messages are kept | `make -C k8s-lab-analytics test-ingest` | yes |
| dbt | 6 models, 12 tests | `make -C k8s-lab-analytics dbt-build` | yes |
| Reconciliation | Orders, paid orders and revenue are equal in Postgres and ClickHouse | `make reconcile` | yes |
| Airflow DAG | One pod per model on the cluster | `make -C k8s-lab-analytics dag-run` | no, see [limits](limits.md) |

The end-to-end job creates a new kind cluster with Terraform on every run. Nothing is mocked there.

Versions are pinned: container images and Helm charts by version, GitHub Actions by commit. Dependabot proposes updates once a month for GitHub Actions, the shop packages and the Terraform providers. Images and charts are updated by hand.
