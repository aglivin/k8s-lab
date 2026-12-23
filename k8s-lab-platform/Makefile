KUBECTL := kubectl --context kind-k8s-lab

.PHONY: up cluster platform kafka status down lesson-clean check-broken

up: cluster platform kafka

cluster:
	terraform -chdir=terraform/01-cluster init -input=false
	terraform -chdir=terraform/01-cluster apply -input=false -auto-approve

platform:
	terraform -chdir=terraform/02-platform init -input=false
	terraform -chdir=terraform/02-platform apply -input=false -auto-approve

kafka:
	$(KUBECTL) apply -f kafka/kafka.yaml
	$(KUBECTL) -n streaming rollout status statefulset/kafka --timeout=300s
	$(KUBECTL) apply -f kafka/topics.yaml
	$(KUBECTL) -n streaming wait --for=condition=complete job/create-topics --timeout=180s

status:
	$(KUBECTL) get nodes
	$(KUBECTL) get pods -A
	$(KUBECTL) top nodes

down:
	terraform -chdir=terraform/02-platform destroy -input=false -auto-approve
	terraform -chdir=terraform/01-cluster destroy -input=false -auto-approve

lesson-clean:
	$(KUBECTL) -n lessons delete deploy,sts,job,cronjob,pod,svc,ingress,hpa,pvc,role,rolebinding,secret --all --ignore-not-found
	$(KUBECTL) -n lessons delete configmap --field-selector metadata.name!=kube-root-ca.crt
	$(KUBECTL) -n lessons delete serviceaccount --field-selector metadata.name!=default

check-broken:
	./scripts/check_broken.sh
