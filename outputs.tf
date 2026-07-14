# module-aws-tfc-oidc/outputs.tf

output "role_arn" {
  description = "ARN of the IAM role HCP Terraform will assume. Pass this as TFC_AWS_RUN_ROLE_ARN in the workspace variable set."
  value       = aws_iam_role.this.arn
}

output "role_name" {
  description = "Name of the IAM role."
  value       = aws_iam_role.this.name
}

output "tfc_env_vars" {
  description = "Map of environment variables to set in the HCP Terraform workspace variable set to enable dynamic credentials. Add these via variable_set_environment_variables."
  value = {
    TFC_AWS_PROVIDER_AUTH = "true"
    TFC_AWS_RUN_ROLE_ARN  = aws_iam_role.this.arn
  }
}
