include "root" {
  path = find_in_parent_folders()
}

terraform {
  source = "${get_repo_root()}/terraform/_modules/eks"
}

dependency "vpc" {
  config_path = "../vpc"
}

inputs = {
  cluster_name = "eks-common"
  region       = "us-east-1"
  vpc_id       = dependency.vpc.outputs.vpc_id
  subnets      = dependency.vpc.outputs.private_subnets

  # Floci: no public EKS AMI SSM params, caller is account root, no real IAM user
  use_latest_ami_release_version           = false
  enable_cluster_creator_admin_permissions = false
  admin_user_arn                           = null
}
