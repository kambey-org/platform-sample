data "aws_caller_identity" "current" {}

resource "aws_iam_role" "eks_tofu_apply" {
  assume_role_policy = data.aws_iam_policy_document.trust.json
  name               = "eks-tofu-apply"
}

resource "aws_iam_role_policy_attachment" "eks_tofu_apply" {
  role       = aws_iam_role.eks_tofu_apply.name
  policy_arn = aws_iam_policy.eks_tofu_apply.arn
}


resource "aws_iam_policy" "eks_tofu_apply" {
  name   = "eks-tofu-apply"
  path   = "/"
  policy = data.aws_iam_policy_document.eks_tofu_apply.json
}
data "aws_iam_policy_document" "eks_tofu_apply" {
  statement {
    actions = [
      "ec2:CreateTags",
      "ec2:DeleteTags",
      "ec2:DescribeAccountAttributes",
      "ec2:DescribeKeyPairs",
      "ec2:DescribeLaunchTemplateVersions",
      "ec2:DescribeLaunchTemplates",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeVpcs"
    ]
    resources = ["*"]
  }
  statement {
    actions = [
      "eks:AssociateAccessPolicy",
      "eks:CreateAccessEntry",
      "eks:CreateCluster",
      "eks:CreateNodegroup",
      "eks:DeleteAccessEntry",
      "eks:DeleteCluster",
      "eks:DeleteNodegroup",
      "eks:DescribeAccessEntry",
      "eks:DescribeCluster",
      "eks:DescribeNodegroup",
      "eks:DescribeUpdate",
      "eks:DisassociateAccessPolicy",
      "eks:ListAssociatedAccessPolicies",
      "eks:ListTagsForResource",
      "eks:ListUpdates",
      "eks:TagResource",
      "eks:UntagResource",
      "eks:UpdateAccessEntry",
      "eks:UpdateClusterConfig",
      "eks:UpdateNodegroupConfig",
      "eks:UpdateNodegroupVersion",
      "eks:UpdateClusterVersion"
    ]
    resources = ["*"]
  }
  statement {
    actions = [
      "iam:CreateServiceLinkedRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:DeleteRolePolicy",
      "iam:ListInstanceProfilesForRole"
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/k8s-lab/eks/*"]


  }
  statement {
    actions = [
      "iam:PassRole"
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/k8s-lab/eks/*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["eks.amazonaws.com", "ec2.amazonaws.com"]
    }
  }
  statement {
    actions = [
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/k8s-lab/eks/*"]

    condition {
      test     = "ArnEquals"
      variable = "iam:PolicyARN"
      values = [
        "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy",
        "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
        "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
        "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
      ]
    }
    condition {
      test     = "ArnEquals"
      variable = "iam:PermissionsBoundary"
      values = [
        aws_iam_policy.k8s_lab_eks_boundary.arn
      ]
    }
  }
  statement {
    actions = [
      "iam:CreateRole",
      "iam:PutRolePolicy",
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/k8s-lab/eks/*"]

    condition {
      test     = "ArnEquals"
      variable = "iam:PermissionsBoundary"
      values = [
        aws_iam_policy.k8s_lab_eks_boundary.arn
      ]
    }
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    actions = [
      "s3:DeleteObject",
      "s3:GetObject",
      "s3:PutObject"
    ]
    resources = [
      "${aws_s3_bucket.state.arn}/k8s-lab/aws/eks/*",
    ]
  }
  statement {
    actions = [
      "s3:GetObject",
    ]
    resources = [
      "${aws_s3_bucket.state.arn}/k8s-lab/aws/vpc/terraform.tfstate"
    ]
  }
}
resource "aws_iam_role" "eks_tofu_plan" {
  assume_role_policy = data.aws_iam_policy_document.trust_pr.json
  name               = "eks-tofu-plan"
}

resource "aws_iam_role_policy_attachment" "eks_tofu_plan" {
  role       = aws_iam_role.eks_tofu_plan.name
  policy_arn = aws_iam_policy.eks_tofu_plan.arn
}


resource "aws_iam_policy" "eks_tofu_plan" {
  name   = "eks-tofu-plan"
  path   = "/"
  policy = data.aws_iam_policy_document.eks_tofu_plan.json
}
data "aws_iam_policy_document" "eks_tofu_plan" {
  statement {
    actions = [
      "ec2:DescribeAccountAttributes",
      "ec2:DescribeKeyPairs",
      "ec2:DescribeLaunchTemplateVersions",
      "ec2:DescribeLaunchTemplates",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeVpcs"
    ]
    resources = ["*"]
  }
  statement {
    actions = [
      "eks:DescribeAccessEntry",
      "eks:DescribeCluster",
      "eks:DescribeNodegroup",
      "eks:DescribeUpdate",
      "eks:ListAssociatedAccessPolicies",
      "eks:ListTagsForResource",
      "eks:ListUpdates",
    ]
    resources = ["*"]
  }
  statement {
    actions = [
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:ListInstanceProfilesForRole"
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/k8s-lab/eks/*"]


  }

  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    actions = [
      "s3:GetObject",
    ]
    resources = [
      "${aws_s3_bucket.state.arn}/k8s-lab/aws/vpc/terraform.tfstate",
      "${aws_s3_bucket.state.arn}/k8s-lab/aws/eks/terraform.tfstate"
    ]
  }
  statement {
    actions = [
      "s3:GetObject",
      "s3:DeleteObject",
      "s3:PutObject"
    ]
    resources = ["${aws_s3_bucket.state.arn}/k8s-lab/aws/eks/terraform.tfstate.tflock"]
  }
}