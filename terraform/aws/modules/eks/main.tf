data "aws_caller_identity" "current" {}
locals {
  flatten_pod_identity = flatten([
    for name, addon in var.k8s_addons : [
      for arn in addon.pod_identity.policy_arns : {
        addon_name = name
        policy_arn = arn
      }
    ] if addon.pod_identity != null
  ])
  account_id               = data.aws_caller_identity.current.account_id
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundaries/k8s_lab_eks_boundary"
}
resource "aws_eks_cluster" "main" {
  name = "k8s-lab-cluster"

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  role_arn = aws_iam_role.cluster.arn
  version  = "1.35"

  vpc_config {
    subnet_ids = var.private_subnet_ids
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster_AmazonEKSClusterPolicy,
  ]
}

resource "aws_iam_role" "cluster" {
  name                 = "eks-cluster-k8s-lab"
  path                 = "/k8s-lab/eks/"
  permissions_boundary = local.permissions_boundary_arn

  assume_role_policy = data.aws_iam_policy_document.cluster.json
}
data "aws_iam_policy_document" "cluster" {
  statement {
    actions = [
      "sts:AssumeRole",
      "sts:TagSession"
    ]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "cluster_AmazonEKSClusterPolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.cluster.name
}

resource "aws_eks_node_group" "workers" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "workers"
  node_role_arn   = aws_iam_role.worker_nodes.arn
  subnet_ids      = var.private_subnet_ids
  instance_types  = var.workers_instance_types

  scaling_config {
    desired_size = var.workers_desired_size
    max_size     = var.workers_max_size
    min_size     = var.workers_min_size
  }

  update_config {
    max_unavailable = 1
  }

  depends_on = [
    aws_iam_role_policy_attachment.worker_nodes_AmazonEKSWorkerNodePolicy,
    aws_iam_role_policy_attachment.worker_nodes_AmazonEKS_CNI_Policy,
    aws_iam_role_policy_attachment.worker_nodes_AmazonEC2ContainerRegistryPullOnly,
    aws_eks_addon.addons_pre_node_init
  ]
}

resource "aws_iam_role" "worker_nodes" {
  name                 = "eks-worker_nodes-k8s-lab"
  path                 = "/k8s-lab/eks/"
  assume_role_policy   = data.aws_iam_policy_document.worker_nodes.json
  permissions_boundary = local.permissions_boundary_arn
}

data "aws_iam_policy_document" "worker_nodes" {
  statement {
    actions = [
      "sts:AssumeRole",
      "sts:TagSession"
    ]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }

}

resource "aws_iam_role_policy_attachment" "worker_nodes_AmazonEKSWorkerNodePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.worker_nodes.name
}
resource "aws_iam_role_policy_attachment" "worker_nodes_AmazonEKS_CNI_Policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.worker_nodes.name
}
resource "aws_iam_role_policy_attachment" "worker_nodes_AmazonEC2ContainerRegistryPullOnly" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
  role       = aws_iam_role.worker_nodes.name
}

resource "aws_iam_role" "admin_role" {
  name                 = "k8s_admin_role"
  path                 = "/k8s-lab/eks/"
  permissions_boundary = local.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
      },
    ]
  })

}

resource "aws_eks_access_entry" "admin" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_role.admin_role.arn
  type          = "STANDARD"
}

resource "aws_eks_access_entry" "argocd" {
  count         = var.argocd_role_arn != null ? 1 : 0
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = var.argocd_role_arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "admin" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_eks_access_entry.admin.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}
resource "aws_eks_access_policy_association" "argocd" {
  count         = var.argocd_role_arn != null ? 1 : 0
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_eks_access_entry.argocd[0].principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}
resource "aws_iam_role_policy" "admin_describe_cluster" {
  name = "k8s_admin_describe_cluster"
  role = aws_iam_role.admin_role.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "eks:DescribeCluster",
        ]
        Effect   = "Allow"
        Resource = aws_eks_cluster.main.arn
      },
    ]
  })
}

resource "aws_eks_addon" "addons_post_node_init" {
  depends_on = [
    aws_eks_node_group.workers
  ]
  for_each                    = { for key, val in var.k8s_addons : key => val if val.post_node_init }
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = each.key
  addon_version               = each.value.addon_version
  resolve_conflicts_on_update = each.value.resolve_conflicts_on_update
  resolve_conflicts_on_create = each.value.resolve_conflicts_on_create
  dynamic "pod_identity_association" {
    for_each = each.value.pod_identity != null ? [each.value.pod_identity] : []
    content {
      service_account = pod_identity_association.value.service_account
      role_arn        = aws_iam_role.addon_roles[each.key].arn
    }
  }
}
resource "aws_eks_addon" "addons_pre_node_init" {

  for_each                    = { for key, val in var.k8s_addons : key => val if !val.post_node_init }
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = each.key
  addon_version               = each.value.addon_version
  resolve_conflicts_on_update = each.value.resolve_conflicts_on_update
  resolve_conflicts_on_create = each.value.resolve_conflicts_on_create
  dynamic "pod_identity_association" {
    for_each = each.value.pod_identity != null ? [each.value.pod_identity] : []
    content {
      service_account = pod_identity_association.value.service_account
      role_arn        = aws_iam_role.addon_roles[each.key].arn
    }
  }
}

resource "aws_iam_role" "addon_roles" {
  for_each             = { for key, val in var.k8s_addons : key => val if val.pod_identity != null }
  assume_role_policy   = data.aws_iam_policy_document.pod_identity_assume_role.json
  name                 = "k8s-lab-addon-role-${each.key}"
  path                 = "/k8s-lab/eks/"
  permissions_boundary = local.permissions_boundary_arn
}

resource "aws_iam_role_policy_attachment" "addon_roles" {
  for_each   = { for i in local.flatten_pod_identity : "${i.addon_name}-${basename(i.policy_arn)}" => i }
  policy_arn = each.value.policy_arn
  role       = aws_iam_role.addon_roles[each.value.addon_name].name
}

data "aws_iam_policy_document" "pod_identity_assume_role" {
  statement {
    actions = [
      "sts:AssumeRole",
      "sts:TagSession"
    ]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }

}