NODES := k8s-lab-control-plane k8s-lab-worker k8s-lab-worker2
KUBECTL := kubectl --context kind-k8s-lab

.PHONY: up stop start status

up:
	$(MAKE) -C k8s-lab-platform up
	$(MAKE) -C k8s-lab-shop image deploy
	$(MAKE) -C k8s-lab-analytics images deploy

stop:
	docker stop $(NODES)

start:
	docker start $(NODES)
	until $(KUBECTL) get --raw /readyz >/dev/null 2>&1; do sleep 2; done
	$(KUBECTL) wait --for=condition=Ready nodes --all --timeout=120s

status:
	$(MAKE) -C k8s-lab-platform status
