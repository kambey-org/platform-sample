data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "state" {
  bucket = "kamey-org-platform-state"
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 30 }
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}

data "aws_iam_policy_document" "tls_only" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.tls_only.json
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:kambey-org@338612941/platform-sample@1381344038:environment:prod"]
    }
  }
}

resource "aws_iam_role" "pipeline" {
  name               = "github-k8s-lab-state"
  assume_role_policy = data.aws_iam_policy_document.trust.json
}

data "aws_iam_policy_document" "state_access" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/k8s-lab/*"]
  }
}
resource "aws_iam_role_policy" "state_access" {
  role   = aws_iam_role.pipeline.id
  policy = data.aws_iam_policy_document.state_access.json
}
data "aws_iam_policy_document" "secretmanager_access" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [
                  "arn:aws:secretsmanager:eu-north-1:${data.aws_caller_identity.current.account_id}:secret:k8s-lab-bootstrap/k8s-lab-sa-pub-??????",
                  "arn:aws:secretsmanager:eu-north-1:${data.aws_caller_identity.current.account_id}:secret:k8s-lab-bootstrap/k8s-lab-sa-key-??????"
                ]
  }
}
resource "aws_iam_role_policy" "secretmanager_access" {
  role   = aws_iam_role.pipeline.id
  policy = data.aws_iam_policy_document.secretmanager_access.json
}

data "aws_iam_policy_document" "trust_pr" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:kambey-org@338612941/platform-sample@1381344038:environment:dev"]
    }
  }
}

resource "aws_iam_role" "pull_request" {
  name               = "github-k8s-lab-state-readonly"
  assume_role_policy = data.aws_iam_policy_document.trust_pr.json
}

data "aws_iam_policy_document" "state_readonly" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.state.arn}/k8s-lab/*"]
  }
}
resource "aws_iam_role_policy" "state_readonly" {
  role   = aws_iam_role.pull_request.id
  policy = data.aws_iam_policy_document.state_readonly.json
}

data "aws_iam_policy_document" "k8s_lab_eks_boundary" {
  statement {
    effect = "Deny"
    actions = [
      "iam:CreateRole",
      "iam:PutRolePolicy",
      "iam:AttachRolePolicy",
      "iam:PutRolePermissionsBoundary",
      "iam:CreatePolicyVersion",
      "iam:UpdateAssumeRolePolicy",
      "iam:CreateUser",
      "iam:CreateAccessKey",
      "iam:PassRole",
      "organizations:*",
    ]
    resources = ["*"]

  }
  statement {
    effect    = "Allow"
    actions   = ["*"]
    resources = ["*"]

  }

}

resource "aws_iam_policy" "k8s_lab_eks_boundary" {
  name        = "k8s_lab_eks_boundary"
  description = "Permission boundary for k8s_lab_eks roles"
  path        = "/boundaries/"
  policy      = data.aws_iam_policy_document.k8s_lab_eks_boundary.json
}