terraform {
  backend "s3" {
    bucket       = "kamey-org-platform-state"
    key          = "k8s-lab/aws/lab-identity/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}