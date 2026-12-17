terraform {
  backend "s3" {
    bucket       = "kamey-org-platform-state"
    key          = "k8s-lab/aws/vpc/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}