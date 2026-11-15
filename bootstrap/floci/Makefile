.PHONY: floci infra aws-profile kubeconfig argocd prepare git root destroy
all: floci infra aws-profile kubeconfig argocd prepare git root

export TG_TF_PATH := tofu
export KUBECONFIG := $(CURDIR)/.kubeconfig
TF := ../../terraform/floci
NODE := floci-aws-eks-eks-common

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

prepare: ## ingress-ready node label (ingress-nginx hostPort), `standard` StorageClass, `ca` secret for the cert-manager ClusterIssuer
	kubectl label node --all ingress-ready=true --overwrite
	kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.31/deploy/local-path-storage.yaml
	kubectl apply -f storageclass.yaml
	kubectl create ns ingress 2>/dev/null || true
	kubectl create secret generic -n ingress ca --from-file=tls.crt=../kind/ca.crt --from-file=tls.key=../kind/ca.key 2>/dev/null || true

git: ## Copy committed HEAD of this repo into the k3s container for the in-cluster git server (re-run after every commit)
	rm -rf $${TMPDIR:-/tmp}/floci-repo.git
	git clone -q --bare ../.. $${TMPDIR:-/tmp}/floci-repo.git
	docker exec $(NODE) sh -c 'mkdir -p /git && find /git -mindepth 1 -delete'
	docker cp $${TMPDIR:-/tmp}/floci-repo.git/. $(NODE):/git/
	docker exec $(NODE) chown -R 0:0 /git

root: ## Git server + the original _argocd-infra/app.yaml patched for Floci (repo, revision and values from ../../floci.yaml)
	kubectl apply -f local-git-server.yaml
	yq '.spec.source.repoURL = load("../../floci.yaml").repo | .spec.source.targetRevision = load("../../floci.yaml").targetRevision | .spec.source.helm.valueFiles += ["/floci.yaml"]' ../../_argocd-infra/app.yaml | kubectl apply -f -

destroy: ## Delete everything from Floci and stop it
	cd $(TF) && terragrunt run --all --non-interactive -- destroy -auto-approve || true
	docker compose down
