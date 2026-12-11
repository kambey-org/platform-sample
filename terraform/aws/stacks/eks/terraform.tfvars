workers_instance_types = ["m7i-flex.large"]
k8s_addons = {
  vpc-cni = {
    addon_version               = "v1.23.3-eksbuild.3"
    resolve_conflicts_on_update = "OVERWRITE"
    post_node_init              = false
    pod_identity = {
      service_account = "aws-node"
      policy_arns     = ["arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"]
    }
  },
  coredns = {
    addon_version               = "v1.14.7-eksbuild.44"
    resolve_conflicts_on_update = "OVERWRITE"
  },
  kube-proxy = {
    addon_version               = "v1.35.3-eksbuild.78"
    resolve_conflicts_on_update = "OVERWRITE"
    post_node_init              = false
  },
  eks-pod-identity-agent = {
    addon_version               = "v1.4.1-eksbuild.3"
    resolve_conflicts_on_update = "OVERWRITE"
    post_node_init              = false
  },
  aws-ebs-csi-driver = {
    addon_version               = "v1.69.0-eksbuild.1"
    resolve_conflicts_on_update = "OVERWRITE"
    pod_identity = {
      service_account = "ebs-csi-controller-sa"
      policy_arns     = ["arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"]
    }
  }
}
