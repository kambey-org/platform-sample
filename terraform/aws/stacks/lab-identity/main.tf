locals {
  issuer_host = "kamey-org-lab-identity.s3.eu-north-1.amazonaws.com/oidc"
}
data "aws_caller_identity" "current" {}
resource "aws_s3_bucket" "lab_identity" {
  bucket = "kamey-org-lab-identity"
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_public_access_block" "lab_identity" {
  bucket                  = aws_s3_bucket.lab_identity.id
  block_public_policy     = false
  restrict_public_buckets = false
  ignore_public_acls      = true
  block_public_acls       = true
}
data "aws_iam_policy_document" "bucket_policy" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.lab_identity.arn, "${aws_s3_bucket.lab_identity.arn}/*"]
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
  statement {
    actions = ["s3:GetObject"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = [
      "${aws_s3_bucket.lab_identity.arn}/oidc/.well-known/openid-configuration",
      "${aws_s3_bucket.lab_identity.arn}/oidc/openid/v1/jwks"
    ]
  }
}

resource "aws_s3_bucket_policy" "bucket_policy" {
  bucket     = aws_s3_bucket.lab_identity.id
  policy     = data.aws_iam_policy_document.bucket_policy.json
  depends_on = [aws_s3_bucket_public_access_block.lab_identity]
}

resource "aws_s3_object" "jwks" {
  bucket       = aws_s3_bucket.lab_identity.id
  key          = "oidc/openid/v1/jwks"
  source       = "${path.module}/oidc/jwks.json"
  content_type = "application/json"
  etag         = filemd5("${path.module}/oidc/jwks.json")
}
resource "aws_s3_object" "openid_configuration" {
  bucket       = aws_s3_bucket.lab_identity.id
  key          = "oidc/.well-known/openid-configuration"
  source       = "${path.module}/oidc/openid-configuration.json"
  content_type = "application/json"
  etag         = filemd5("${path.module}/oidc/openid-configuration.json")
}
resource "aws_iam_openid_connect_provider" "openid" {
  url = "https://${local.issuer_host}"
  client_id_list = [
    "sts.amazonaws.com",
  ]
}

resource "aws_iam_role" "argocd" {
  name               = "argo-cd"
  path               = "/k8s-lab/identity/"
  assume_role_policy = data.aws_iam_policy_document.argocd.json
}

data "aws_iam_policy_document" "argocd" {
  statement {
    actions = [
      "sts:AssumeRoleWithWebIdentity",
    ]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.openid.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:sub"
      values = [
        "system:serviceaccount:argo-cd:argocd-application-controller",
        "system:serviceaccount:argo-cd:argocd-server",
      ]
    }
  }
}

resource "aws_iam_role" "external_secrets_operator" {
  name               = "external-secret-operator"
  path               = "/k8s-lab/identity/"
  assume_role_policy = data.aws_iam_policy_document.external_secrets_operator_trust.json
}

data "aws_iam_policy_document" "external_secrets_operator_trust" {
  statement {
    actions = [
      "sts:AssumeRoleWithWebIdentity",
    ]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.openid.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:sub"
      values = [
        "system:serviceaccount:external-secret-operator:eso-aws",
      ]
    }
  }
}
data "aws_iam_policy_document" "external_secrets_operator" {
  statement {
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret"
    ]

    resources = [
      "arn:aws:secretsmanager:eu-north-1:${data.aws_caller_identity.current.account_id}:secret:k8s-lab/*",
    ]
  }
}
resource "aws_iam_role_policy" "external_secrets_operator" {
  role   = aws_iam_role.external_secrets_operator.id
  policy = data.aws_iam_policy_document.external_secrets_operator.json
}
resource "aws_secretsmanager_secret" "k8s_lab_sa_key" {
  name = "k8s-lab-bootstrap/k8s-lab-sa-key"
  lifecycle { prevent_destroy = true }
}
resource "aws_secretsmanager_secret" "k8s_lab_sa_pub" {
  name = "k8s-lab-bootstrap/k8s-lab-sa-pub"
  lifecycle { prevent_destroy = true }
}