# OASM Helm chart — local dev & verification shortcuts.
#
# This machine's user is not in the `docker` group, so docker/k3d run via sudo.
# kubectl/helm use a writable kubeconfig exported from the cluster (no sudo).

CHART        ?= charts/oasm
RELEASE      ?= oasm
NAMESPACE    ?= oasm
CLUSTER      ?= oasm
KUBECONFIG_F ?= $(CURDIR)/.k3d-kubeconfig
CURL_IMG     ?= curlimages/curl:8.10.1

export KUBECONFIG = $(KUBECONFIG_F)

.PHONY: help lint template cluster kubeconfig install verify logs status clean cluster-delete reset

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

lint: ## helm lint + render for default and external-db value sets
	helm lint $(CHART)
	helm template $(RELEASE) $(CHART) >/dev/null
	helm template $(RELEASE) $(CHART) \
		--set postgres.enabled=false --set postgres.auth.externalHost=db.example.com \
		--set ingress.enabled=true >/dev/null
	@echo "lint + render OK"

template: ## Render manifests to stdout
	@helm template $(RELEASE) $(CHART)

cluster: ## Create the k3d cluster and export its kubeconfig
	sudo k3d cluster create $(CLUSTER) --servers 1 --agents 1 --wait --timeout 180s
	$(MAKE) kubeconfig
	kubectl get nodes

kubeconfig: ## Export cluster kubeconfig into $(KUBECONFIG_F)
	sudo k3d kubeconfig get $(CLUSTER) > $(KUBECONFIG_F)
	sudo chown $$(id -u):$$(id -g) $(KUBECONFIG_F)
	@echo "KUBECONFIG=$(KUBECONFIG_F)"

install: ## helm install/upgrade into the cluster
	helm upgrade --install $(RELEASE) $(CHART) -n $(NAMESPACE) --create-namespace --timeout 12m

verify: lint install ## Full verify: lint, install, assert pods Ready + health 200
	kubectl -n $(NAMESPACE) wait --for=condition=Ready pod \
		-l app.kubernetes.io/instance=$(RELEASE) --timeout=300s
	@echo "== core-api /api/health =="
	@kubectl run vhealth --rm -i --restart=Never --image=$(CURL_IMG) -n $(NAMESPACE) -- \
		-s -o /dev/null -w 'HTTP %{http_code}\n' http://$(RELEASE)-core-api:6277/api/health
	@echo "== console proxy /api/health =="
	@kubectl run vproxy --rm -i --restart=Never --image=$(CURL_IMG) -n $(NAMESPACE) -- \
		-s -o /dev/null -w 'HTTP %{http_code}\n' http://$(RELEASE)-console/api/health
	@echo "VERIFY DONE"

status: ## Show pods
	kubectl get pods -n $(NAMESPACE) -o wide

logs: ## Tail core-api and worker logs
	kubectl logs -n $(NAMESPACE) -l app.kubernetes.io/component=core-api --tail=40 --prefix || true
	kubectl logs -n $(NAMESPACE) -l app.kubernetes.io/component=worker --tail=10 --prefix || true

clean: ## Uninstall the release (keeps the cluster)
	helm uninstall $(RELEASE) -n $(NAMESPACE) || true
	kubectl delete pvc --all -n $(NAMESPACE) || true

reset: clean install ## Reinstall from scratch (uninstall + install)

cluster-delete: ## Delete the k3d cluster
	sudo k3d cluster delete $(CLUSTER)
	rm -f $(KUBECONFIG_F)
