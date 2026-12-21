data "terraform_remote_state" "vpcs" {
  backend = "s3"

  config = {
    bucket = "kamey-org-platform-state"
    key    = "k8s-lab/aws/vpc/terraform.tfstate"
    region = "eu-north-1"
  }
}

data "terraform_remote_state" "lab_identity" {
  backend = "s3"

  config = {
    bucket = "kamey-org-platform-state"
    key    = "k8s-lab/aws/lab-identity/terraform.tfstate"
    region = "eu-north-1"
  }
}
module "eks_k8s" {
  source                 = "../../modules/eks"
  private_subnet_ids     = data.terraform_remote_state.vpcs.outputs.private_subnet_ids
  workers_desired_size   = var.workers_desired_size
  workers_max_size       = var.workers_max_size
  workers_min_size       = var.workers_min_size
  workers_instance_types = var.workers_instance_types
  k8s_addons             = var.k8s_addons
  argocd_role_arn        = data.terraform_remote_state.lab_identity.outputs.argocd_arn
}