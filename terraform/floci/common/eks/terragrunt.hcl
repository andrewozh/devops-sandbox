include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/terraform/_modules/eks"
}

dependency "vpc" {
  config_path = "../vpc"
}

dependency "kube_admin" {
  config_path = "../../iam/users"
}

inputs = {
  cluster_name = "eks-common"
  region       = "us-east-1"
  vpc_id       = dependency.vpc.outputs.vpc_id
  subnets      = dependency.vpc.outputs.private_subnets

  # Floci: no public EKS AMI SSM params, caller is account root, no real IAM user
  use_latest_ami_release_version           = false
  enable_cluster_creator_admin_permissions = false

  access_entries = {
    kube_admin = {
      principal_arn = dependency.kube_admin.outputs.arns["kube-admin"]
      type          = "STANDARD"
      policy_associations = {
        admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }
}
