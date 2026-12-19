.PHONY: floci infra aws-profile kubeconfig argocd ca ca-secret trust-ca untrust-ca prepare git root vault stop start dnsmasq dnsmasq-config dnsmasq-start dnsmasq-resolver dnsmasq-test dnsmasq-remove destroy
all: floci infra aws-profile kubeconfig argocd prepare git root

export TG_TF_PATH := tofu
export KUBECONFIG := $(CURDIR)/.kubeconfig
TF := ../../terraform/floci
NODE := floci-aws-eks-eks-common
BREW := $(shell brew --prefix 2>/dev/null)
DOMAIN := home.lab

floci: ## Start Floci (needs Docker)
	docker compose up -d

infra: floci ## 1. All Floci infrastructure with one command: vpc, iam users, eks (terragrunt orders them)
	cd $(TF) && terragrunt run --all --non-interactive -- apply -auto-approve

aws-profile: ## 2. aws-cli profile `floci`: endpoint, region and the kube-admin key from terraform outputs
	@cd $(TF)/iam/users && \
	aws configure set aws_access_key_id "$$(terragrunt output -json access_key_ids | jq -r '.["kube-admin"]')" --profile floci && \
	aws configure set aws_secret_access_key "$$(terragrunt output -json access_key_secrets | jq -r '.["kube-admin"]')" --profile floci && \
	aws configure set region us-east-1 --profile floci && \
	aws configure set endpoint_url http://localhost:4566 --profile floci

kubeconfig: ## 3. kubeconfig for the cluster (written to ./.kubeconfig, token auth through the floci profile)
	aws eks update-kubeconfig --name eks-common --profile floci

argocd: ## Deploy argocd as Helm Chart (trimmed)
	kubectl create ns argocd || true
	helm dependency build ../../_argocd
	helm upgrade --install argocd ../../_argocd -n argocd \
		-f ../../_argocd/values-override.yaml -f values-floci.yaml --wait --timeout 10m
	# UI: kubectl -n argocd port-forward svc/argocd-server 8080:80 (auth is disabled in values-override.yaml)

# The CA is trusted system-wide, so it is name-constrained: even with its key leaked it can only sign these names
CA_NAMES := $(DOMAIN) localhost.floci.io
comma := ,
space := $(empty) $(empty)

ca: ## Generate a name-constrained CA for the ingress certificates (10 years, once; ./.ca is gitignored)
	@test -s .ca/ca.crt || { mkdir -p .ca && openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
		-keyout .ca/ca.key -out .ca/ca.crt -subj "/CN=floci $(DOMAIN) CA" \
		-addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" \
		-addext "nameConstraints=critical,$(subst $(space),$(comma),$(foreach n,$(CA_NAMES),permitted;DNS:$(n)))" 2>/dev/null \
		&& chmod 600 .ca/ca.key && echo "generated .ca/ca.crt"; }

ca-secret: ca ## `ca` secret for the cert-manager ClusterIssuer; certificates signed by another CA are reissued
	kubectl create ns ingress 2>/dev/null || true
	@if [ "$$(kubectl get secret -n ingress ca -o jsonpath='{.data.tls\.crt}' 2>/dev/null | base64 -d)" != "$$(cat .ca/ca.crt)" ]; then \
		kubectl delete secret -n ingress ca --ignore-not-found && \
		kubectl create secret tls -n ingress ca --cert=.ca/ca.crt --key=.ca/ca.key && \
		{ kubectl get crd certificates.cert-manager.io >/dev/null 2>&1 || exit 0; } && \
		kubectl get certificate -A -o jsonpath='{range .items[*]}{.metadata.namespace} {.spec.secretName}{"\n"}{end}' | \
			while read ns s; do kubectl delete secret -n $$ns $$s --ignore-not-found; done; \
	fi

trust-ca: ca ## Trust the CA in the macOS system keychain, replacing an older one with the same name (asks for sudo)
	@while sudo security delete-certificate -c "floci $(DOMAIN) CA" /Library/Keychains/System.keychain >/dev/null 2>&1; do :; done
	sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain .ca/ca.crt

untrust-ca: ## Remove the CA from the macOS system keychain (asks for sudo)
	sudo security delete-certificate -c "floci $(DOMAIN) CA" /Library/Keychains/System.keychain

prepare: ca-secret ## ingress-ready node label (ingress-nginx hostPort), `standard` StorageClass
	kubectl label node --all ingress-ready=true --overwrite
	kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.31/deploy/local-path-storage.yaml
	kubectl apply -f storageclass.yaml

git: ## Copy committed HEAD of this repo into the k3s container for the in-cluster git server (re-run after every commit)
	rm -rf $${TMPDIR:-/tmp}/floci-repo.git
	git clone -q --bare ../.. $${TMPDIR:-/tmp}/floci-repo.git
	docker exec $(NODE) sh -c 'mkdir -p /git && find /git -mindepth 1 -delete'
	docker cp $${TMPDIR:-/tmp}/floci-repo.git/. $(NODE):/git/
	docker exec $(NODE) chown -R 0:0 /git

root: ## Git server + the original _argocd-infra/app.yaml patched for Floci (repo, revision and values from ../../floci.yaml)
	kubectl apply -f local-git-server.yaml
	kubectl rollout status deploy/git-server -n default --timeout=300s
	yq '.spec.source.repoURL = load("../../floci.yaml").repo | .spec.source.targetRevision = load("../../floci.yaml").targetRevision | .spec.source.helm.valueFiles += ["/floci.yaml"]' ../../_argocd-infra/app.yaml | kubectl apply -f -

vault: ## Sync the vault app (no autosync), initialize and unseal Vault; keys and root token in ./.secret (gitignored). Safe to re-run
	@app="$$(yq '.global.env' ../../floci.yaml)-vault"; \
	until kubectl get application $$app -n argocd >/dev/null 2>&1; do echo "waiting for application $$app"; sleep 5; done; \
	opts="$$(kubectl get application $$app -n argocd -o json | jq -c '.spec.syncPolicy.syncOptions')"; \
	kubectl patch application $$app -n argocd --type merge -p "{\"operation\":{\"sync\":{\"syncOptions\":$$opts}}}"; \
	until kubectl get pod vault-0 -n vault >/dev/null 2>&1; do echo "waiting for vault-0"; sleep 5; done; \
	kubectl wait --for=jsonpath='{.status.phase}'=Running pod/vault-0 -n vault --timeout=300s; \
	until [ -n "$$(kubectl exec -n vault vault-0 -- vault status -format=json 2>/dev/null)" ]; do sleep 3; done; \
	if [ "$$(kubectl exec -n vault vault-0 -- vault status -format=json 2>/dev/null | jq -r .initialized)" != "true" ]; then \
		kubectl exec -n vault vault-0 -- vault operator init > .secret && chmod 600 .secret && echo "initialized, keys in .secret"; \
	fi; \
	[ -s .secret ] || { echo "Vault is initialized but ./.secret is missing: cannot unseal"; exit 1; }; \
	if [ "$$(kubectl exec -n vault vault-0 -- vault status -format=json 2>/dev/null | jq -r .sealed)" = "true" ]; then \
		grep "Unseal Key" .secret | awk '{print $$4}' | head -3 | while read key; do kubectl exec -n vault vault-0 -- vault operator unseal $$key >/dev/null; done; \
	fi; \
	kubectl exec -n vault vault-0 -- vault status | grep -E "^(Initialized|Sealed)"

# Local wildcard DNS: every *.$(DOMAIN) -> 127.0.0.1 (instead of editing /etc/hosts for each ingress host).
# dnsmasq answers, macOS sends only $(DOMAIN) queries to it through /etc/resolver. Needs sudo for port 53 and /etc/resolver.
dnsmasq: dnsmasq-config dnsmasq-start dnsmasq-resolver dnsmasq-test ## Set up wildcard DNS for home.lab (asks for sudo)

dnsmasq-config: ## dnsmasq config: address=/home.lab/127.0.0.1 (Homebrew dnsmasq, no sudo)
	@command -v dnsmasq >/dev/null || { echo "install it first: brew install dnsmasq"; exit 1; }
	@mkdir -p $(BREW)/etc/dnsmasq.d
	@echo "address=/$(DOMAIN)/127.0.0.1" > $(BREW)/etc/dnsmasq.d/$(DOMAIN).conf
	@grep -q '^conf-dir=$(BREW)/etc/dnsmasq.d' $(BREW)/etc/dnsmasq.conf || echo 'conf-dir=$(BREW)/etc/dnsmasq.d/,*.conf' >> $(BREW)/etc/dnsmasq.conf
	@echo "wrote $(BREW)/etc/dnsmasq.d/$(DOMAIN).conf"

dnsmasq-start: ## Start dnsmasq as a root service (port 53)
	sudo brew services start dnsmasq

dnsmasq-resolver: ## Send only *.home.lab queries to dnsmasq
	sudo mkdir -p /etc/resolver
	echo "nameserver 127.0.0.1" | sudo tee /etc/resolver/$(DOMAIN) >/dev/null

dnsmasq-test: ## Check that names resolve through dnsmasq and through the macOS resolver
	@sleep 1; dig +short @127.0.0.1 grafana.$(DOMAIN)
	@dscacheutil -q host -a name grafana.$(DOMAIN) | grep ip_address

dnsmasq-remove: ## Undo dnsmasq setup for $(DOMAIN)
	sudo rm -f /etc/resolver/$(DOMAIN)
	rm -f $(BREW)/etc/dnsmasq.d/$(DOMAIN).conf
	sudo brew services stop dnsmasq

stop: ## Stop everything Floci runs (frees CPU and memory), state is kept; `make start` brings it back
	-docker stop floci-ingress-proxy
	@ids="$$(docker ps -q --filter label=floci_emulator=floci-aws)"; [ -z "$$ids" ] || docker stop -t 30 $$ids
	docker compose stop

start: ## Start Floci again after `make stop` (Floci re-adopts its cluster; the restart refreshes Docker Desktop's stale port forward)
	docker compose up -d --force-recreate
	@until curl -sf -m 2 http://localhost:4566/_floci/health >/dev/null; do sleep 2; done
	@ids="$$(docker ps -aq --filter label=floci_emulator=floci-aws)"; [ -z "$$ids" ] || docker restart $$ids
	@until kubectl get nodes --request-timeout=8s >/dev/null 2>&1; do sleep 5; done
	kubectl wait --for=condition=Ready node --all --timeout=300s
	# Vault comes back sealed: make vault

destroy: ## Delete everything from Floci and stop it (also containers and volumes Floci leaves behind, e.g. the ECR registry, and the terraform state)
	cd $(TF) && terragrunt run --all --non-interactive -- destroy -auto-approve || true
	@ids="$$(docker ps -aq --filter label=floci_emulator=floci-aws)"; [ -z "$$ids" ] || docker rm -f $$ids
	docker compose down
	@vols="$$(docker volume ls -q --filter name=floci-aws)"; [ -z "$$vols" ] || docker volume rm $$vols
	rm -rf $(TF)/.state
