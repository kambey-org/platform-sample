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
