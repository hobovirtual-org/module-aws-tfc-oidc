# module-aws-tfc-oidc/variables.tf

variable "tfc_organization_name" {
  type        = string
  description = "HCP Terraform organization name (e.g. 'crenaud-org'). Used to scope the IAM role trust policy to this organization only."

  validation {
    condition     = length(var.tfc_organization_name) > 0
    error_message = "tfc_organization_name must not be empty."
  }
}

variable "tfc_project_name" {
  type        = string
  description = "HCP Terraform project name the workspace belongs to. Used to scope the trust policy. Use '*' to allow any project within the organization."
  default     = "*"
}

variable "tfc_workspace_name" {
  type        = string
  description = "HCP Terraform workspace name to scope the trust policy to. Must be an exact workspace name — wildcards are not permitted for security reasons."

  validation {
    condition     = length(var.tfc_workspace_name) > 0 && !can(regex("\\*", var.tfc_workspace_name))
    error_message = "tfc_workspace_name must be an exact workspace name. Wildcards are not permitted — use one module call per workspace."
  }
}

variable "oidc_provider_arn" {
  type        = string
  description = "ARN of the existing aws_iam_openid_connect_provider for app.terraform.io. Created once per AWS account in aws-oidc.tf — pass the output here."

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:oidc-provider/app\\.terraform\\.io$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn must be a valid IAM OIDC provider ARN for app.terraform.io."
  }
}

variable "role_name" {
  type        = string
  description = "Name for the IAM role. Defaults to 'hcp-tfc-<workspace_name>'. Must be unique within the AWS account."
  default     = null
}

variable "role_description" {
  type        = string
  description = "Description for the IAM role."
  default     = "Assumed by HCP Terraform for dynamic credential authentication."
}

variable "max_session_duration" {
  type        = number
  description = "Maximum session duration in seconds for the IAM role. Defaults to 3600 (1 hour). HCP Terraform plan + apply phases each get a fresh token so 1 hour is sufficient."
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 (1h) and 43200 (12h)."
  }
}

variable "policy_arns" {
  type        = list(string)
  description = "List of IAM managed policy ARNs to attach to the role. Prefer scoped policies over AdministratorAccess for production workspaces."
  default     = []

  validation {
    condition = alltrue([
      for arn in var.policy_arns : can(regex("^arn:aws:iam::", arn))
    ])
    error_message = "Each policy_arn must be a valid IAM policy ARN starting with 'arn:aws:iam::'."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to the IAM role."
  default     = {}
}
