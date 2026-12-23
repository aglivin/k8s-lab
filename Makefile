KUBECTL := kubectl --context kind-k8s-lab
HELM := helm --kube-context kind-k8s-lab
KIND_LOAD := kind load docker-image --name k8s-lab
DBT_IMAGE := dbt-shop:0.1.0
AIRFLOW_IMAGE := airflow-lab:0.1.0
SCHEDULER := $(KUBECTL) -n airflow exec deploy/airflow-scheduler -c scheduler --
KAFKA_GROUPS := $(KUBECTL) -n streaming exec kafka-0 -- /opt/kafka/bin/kafka-consumer-groups.sh --bootstrap-server kafka.streaming.svc.cluster.local:9092
MEMORY := 512Mi
Q := SELECT event_type, count() AS events FROM raw_order_events FINAL GROUP BY event_type

.PHONY: images dbt-image airflow-image deploy clickhouse airflow dbt-build dag-run dag-status password query lag test-ingest compare compare-clean clean-pods clean

images: dbt-image airflow-image

dbt-image:
	docker build -t $(DBT_IMAGE) dbt
	$(KIND_LOAD) $(DBT_IMAGE)

airflow-image:
	docker build -t $(AIRFLOW_IMAGE) airflow
	$(KIND_LOAD) $(AIRFLOW_IMAGE)

deploy: clickhouse airflow

clickhouse:
	$(KUBECTL) -n analytics delete job clickhouse-init --ignore-not-found
	$(KUBECTL) apply -k clickhouse
	$(KUBECTL) -n analytics rollout status statefulset/clickhouse --timeout=300s
	$(KUBECTL) -n analytics wait --for=condition=complete job/clickhouse-init --timeout=180s

airflow:
	airflow/create-secrets.sh
	$(KUBECTL) apply -f airflow/storage.yaml
	$(KUBECTL) -n airflow rollout status statefulset/airflow-postgres --timeout=300s
	$(HELM) upgrade --install airflow airflow --repo https://airflow.apache.org --version 1.22.0 \
		--namespace airflow --values airflow/values.yaml --timeout 10m \
		--set-string airflowPodAnnotations.image-id=$$(docker images -q $(AIRFLOW_IMAGE))
	$(KUBECTL) -n airflow rollout status deployment --timeout=300s

dbt-build:
	$(KUBECTL) -n analytics delete job dbt-build --ignore-not-found
	$(KUBECTL) apply -f dbt/job.yaml
	$(KUBECTL) -n analytics wait --for=condition=complete job/dbt-build --timeout=120s
	$(KUBECTL) -n analytics logs job/dbt-build

dag-run:
	$(SCHEDULER) airflow dags trigger shop_analytics --conf '{"memory": "$(MEMORY)"}' --output yaml | grep -E 'dag_id|run_id|state'

dag-status:
	$(SCHEDULER) airflow dags list-runs shop_analytics --output table | grep -vE 'alembic|^ *$$'

password:
	@$(KUBECTL) -n airflow get secret airflow-secrets -o jsonpath='{.data.admin-password}' | base64 -d; echo
	@$(KUBECTL) -n analytics get secret clickhouse-credentials -o jsonpath='{.data.password}' | base64 -d; echo

query:
	@clickhouse/ch.sh --format PrettyCompactMonoBlock --query "$(Q)"

lag:
	$(KAFKA_GROUPS) --describe --group clickhouse-shop-orders

test-ingest:
	clickhouse/tests/ingest_test.sh

compare:
	compare/run.sh

compare-clean:
	$(KUBECTL) delete -f compare/postgres.yaml --ignore-not-found
	clickhouse/ch.sh --query "DROP DATABASE IF EXISTS compare SYNC"

clean-pods:
	$(KUBECTL) -n airflow delete pod -l app=dbt --ignore-not-found

clean:
	$(HELM) uninstall airflow -n airflow --ignore-not-found
	$(KUBECTL) delete -f airflow/storage.yaml --ignore-not-found
	$(KUBECTL) -n airflow delete pod -l app=dbt --ignore-not-found
	$(KUBECTL) -n airflow delete pvc data-airflow-postgres-0 --ignore-not-found
	$(KUBECTL) -n airflow delete secret airflow-secrets --ignore-not-found
	$(KUBECTL) -n analytics delete job dbt-build --ignore-not-found
	$(KUBECTL) delete -k clickhouse --ignore-not-found
	$(KUBECTL) -n analytics delete pvc data-clickhouse-0 --ignore-not-found
