output "argocd_arn" { value = aws_iam_role.argocd.arn }
output "external_secrets_operator_arn" { value = aws_iam_role.external_secrets_operator.arn }