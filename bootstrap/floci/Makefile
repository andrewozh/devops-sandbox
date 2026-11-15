.PHONY: floci tf-vpc tf-iam tf-eks user kubeconfig argocd prepare git root init destroy
all: floci tf-vpc tf-iam tf-eks user kubeconfig argocd prepare git root

E := http://localhost:4566
export AWS_DEFAULT_REGION := us-east-1
export TG_TF_PATH := tofu
# Floci ignores credentials for the API, but EKS token auth rejects test/test: kubectl uses the kube-admin key
export KUBECONFIG := $(CURDIR)/.kubeconfig
TF := ../../terraform/floci/common
NODE := floci-aws-eks-eks-common
KUBECTL = read AK SK < .kube-admin.key; export AWS_ACCESS_KEY_ID=$$AK AWS_SECRET_ACCESS_KEY=$$SK; kubectl

floci: ## Start Floci (needs Docker)
	docker compose up -d

tf-vpc: floci ## Create VPC in Floci
	cd $(TF)/vpc && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt apply -auto-approve --non-interactive

tf-eks: tf-vpc tf-iam ## Create EKS cluster (k3s container) in Floci
	cd $(TF)/eks && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt apply -auto-approve --non-interactive

tf-iam: floci ## IAM user (shared iam/user module) + access key for kubectl (EKS token auth rejects test/test)
	cd ../../terraform/floci/iam/users && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt apply -auto-approve --non-interactive

user: tf-iam ## Write the kube-admin key from terraform outputs to ./.kube-admin.key
	@cd ../../terraform/floci/iam/users && echo "$$(terragrunt output -json access_key_ids | jq -r '.["kube-admin"]') $$(terragrunt output -json access_key_secrets | jq -r '.["kube-admin"]')" > $(CURDIR)/.kube-admin.key
	@chmod 600 .kube-admin.key

kubeconfig: user ## Write ./.kubeconfig for the Floci cluster
	AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test aws --endpoint-url $(E) eks update-kubeconfig --name eks-common

argocd: ## Deploy argocd as Helm Chart (trimmed)
	@read AK SK < .kube-admin.key; export AWS_ACCESS_KEY_ID=$$AK AWS_SECRET_ACCESS_KEY=$$SK; \
	kubectl create ns argocd || true; \
	helm dependency build ../../_argocd; \
	helm upgrade --install argocd ../../_argocd -n argocd \
		-f ../../_argocd/values-override.yaml -f values-floci.yaml --wait --timeout 10m
	# Password: admin (set in kind bootstrap); here: kubectl -n argocd get secret argocd-initial-admin-secret

prepare: ## ingress-ready node label (ingress-nginx hostPort), `standard` StorageClass, `ca` secret for the cert-manager ClusterIssuer
	@$(KUBECTL) label node --all ingress-ready=true --overwrite
	@$(KUBECTL) apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.31/deploy/local-path-storage.yaml
	@$(KUBECTL) apply -f storageclass.yaml
	@$(KUBECTL) create ns ingress 2>/dev/null || true
	@$(KUBECTL) create secret generic -n ingress ca --from-file=tls.crt=../kind/ca.crt --from-file=tls.key=../kind/ca.key 2>/dev/null || true

git: ## Copy committed HEAD of this repo into the k3s container for the in-cluster git server (re-run after every commit)
	rm -rf $${TMPDIR:-/tmp}/floci-repo.git
	git clone -q --bare ../.. $${TMPDIR:-/tmp}/floci-repo.git
	docker exec $(NODE) sh -c 'mkdir -p /git && find /git -mindepth 1 -delete'
	docker cp $${TMPDIR:-/tmp}/floci-repo.git/. $(NODE):/git/
	docker exec $(NODE) chown -R 0:0 /git

root: ## Git server + root argocd Application (appsets for the apps listed in ../../floci.yaml)
	@$(KUBECTL) apply -f local-git-server.yaml
	@$(KUBECTL) apply -f app.yaml

destroy: ## Delete cluster and Floci
	cd $(TF)/eks && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt destroy -auto-approve --non-interactive || true
	docker compose down
