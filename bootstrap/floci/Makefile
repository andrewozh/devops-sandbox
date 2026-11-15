.PHONY: floci tf-vpc tf-eks user kubeconfig argocd init destroy
all: floci tf-vpc tf-eks user kubeconfig argocd

E := http://localhost:4566
export AWS_DEFAULT_REGION := us-east-1
export TG_TF_PATH := tofu
# Floci ignores credentials for the API, but EKS token auth rejects test/test: kubectl uses the kube-admin key
export KUBECONFIG := $(CURDIR)/.kubeconfig
TF := ../../terraform/floci/common

floci: ## Start Floci (needs Docker)
	docker compose up -d

tf-vpc: floci ## Create VPC in Floci
	cd $(TF)/vpc && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt apply -auto-approve --non-interactive

tf-eks: tf-vpc ## Create EKS cluster (k3s container) in Floci
	cd $(TF)/eks && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt apply -auto-approve --non-interactive

user: ## IAM user + key for kubectl (EKS token auth rejects test/test)
	@test -s .kube-admin.key || { \
		AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test aws --endpoint-url $(E) iam create-user --user-name kube-admin >/dev/null; \
		AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test aws --endpoint-url $(E) iam create-access-key --user-name kube-admin \
			--query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text > .kube-admin.key; \
		chmod 600 .kube-admin.key; }

kubeconfig: user ## Write ./.kubeconfig for the Floci cluster
	AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test aws --endpoint-url $(E) eks update-kubeconfig --name eks-common

argocd: ## Deploy argocd as Helm Chart (trimmed)
	@read AK SK < .kube-admin.key; export AWS_ACCESS_KEY_ID=$$AK AWS_SECRET_ACCESS_KEY=$$SK; \
	kubectl create ns argocd || true; \
	helm dependency build ../../_argocd; \
	helm upgrade --install argocd ../../_argocd -n argocd \
		-f ../../_argocd/values-override.yaml -f values-floci.yaml --wait --timeout 10m
	# Password: admin (set in kind bootstrap); here: kubectl -n argocd get secret argocd-initial-admin-secret

destroy: ## Delete cluster and Floci
	cd $(TF)/eks && AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terragrunt destroy -auto-approve --non-interactive || true
	docker compose down
