KUBECTL := kubectl --context kind-k8s-lab -n shop
IMAGE := shop-api:0.1.0
SECONDS_LOAD := 45
RATE := 40

.PHONY: test image deploy load psql events clean

test:
	uv run pytest -q

image:
	docker build -t $(IMAGE) .
	kind load docker-image $(IMAGE) --name k8s-lab

deploy:
	$(KUBECTL) apply -f k8s/10-postgres.yaml
	$(KUBECTL) rollout status statefulset/postgres --timeout=180s
	$(KUBECTL) delete job migrate --ignore-not-found
	$(KUBECTL) apply -f k8s/20-migrate.yaml
	$(KUBECTL) wait --for=condition=complete job/migrate --timeout=120s
	$(KUBECTL) apply -f k8s/30-api.yaml -f k8s/40-relay.yaml -f k8s/50-hpa.yaml
	$(KUBECTL) rollout status deployment/shop-api --timeout=180s
	$(KUBECTL) rollout status deployment/relay --timeout=120s

load:
	uv run python load/load.py --seconds $(SECONDS_LOAD) --rate $(RATE)

psql:
	$(KUBECTL) exec -it postgres-0 -- sh -c 'psql -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"'

events:
	kubectl --context kind-k8s-lab -n streaming exec kafka-0 -- /opt/kafka/bin/kafka-console-consumer.sh \
		--bootstrap-server kafka.streaming.svc.cluster.local:9092 --topic shop.orders.v1 \
		--from-beginning --max-messages 5 --timeout-ms 10000 --formatter-property print.key=true

clean:
	$(KUBECTL) delete -f k8s/50-hpa.yaml -f k8s/40-relay.yaml -f k8s/30-api.yaml -f k8s/20-migrate.yaml -f k8s/10-postgres.yaml --ignore-not-found
	$(KUBECTL) delete pvc data-postgres-0 --ignore-not-found
