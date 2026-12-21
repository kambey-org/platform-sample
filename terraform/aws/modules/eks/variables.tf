variable "private_subnet_ids" {
  type = list(string)
}
variable "argocd_role_arn" {
  type    = string
  default = null
}
variable "workers_desired_size" {
  default = 1
  type    = number
}
variable "workers_max_size" {
  default = 3
  type    = number
}
variable "workers_min_size" {
  default = 1
  type    = number
}
variable "workers_instance_types" {
  default = ["t3.medium"]
  type    = list(string)
}

variable "k8s_addons" {
  type = map(object({
    addon_version               = string
    resolve_conflicts_on_update = optional(string, "PRESERVE")
    resolve_conflicts_on_create = optional(string, "OVERWRITE")
    post_node_init              = optional(bool, true)
    pod_identity = optional(object({
      service_account = string
      policy_arns     = list(string)
    }))
  }))
}