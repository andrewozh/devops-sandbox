include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/terraform/_modules/iam/user"
}

# Floci: EKS token auth rejects the fake test/test keys, kubectl needs the key of a real IAM user
inputs = {
  users              = ["kube-admin"]
  create_access_keys = true
}
