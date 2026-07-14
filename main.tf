# module-aws-tfc-oidc/main.tf
#
# Creates a per-workspace IAM role that HCP Terraform can assume via OIDC.
# The trust policy is scoped to a single workspace + run phase — no wildcard on
# workspace name — to limit blast radius to exactly the workspace that needs access.
#
# Prerequisites (managed separately in aws-oidc.tf in the calling repo):
#   aws_iam_openid_connect_provider for https://app.terraform.io must already exist.
#   Pass its ARN as oidc_provider_arn.

locals {
  role_name = var.role_name != null ? var.role_name : "hcp-tfc-${var.tfc_workspace_name}"

  # The sub claim HCP Terraform includes in each JWT.
  # Scoped to: exact org, any project (configurable), exact workspace, any run phase.
  tfc_subject = "organization:${var.tfc_organization_name}:project:${var.tfc_project_name}:workspace:${var.tfc_workspace_name}:run_phase:*"
}

# Trust policy: allows HCP Terraform to call sts:AssumeRoleWithWebIdentity
# using a JWT issued for this specific workspace.
data "aws_iam_policy_document" "tfc_assume_role" {
  statement {
    sid     = "AllowHCPTerraformOIDC"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }

    # Audience must match the value HCP Terraform sets in the JWT aud claim.
    condition {
      test     = "StringEquals"
      variable = "app.terraform.io:aud"
      values   = ["aws.workload.identity"]
    }

    # Subject scoped to this exact workspace + run phase.
    # StringLike is used because run_phase is a wildcard (*).
    condition {
      test     = "StringLike"
      variable = "app.terraform.io:sub"
      values   = [local.tfc_subject]
    }
  }
}

resource "aws_iam_role" "this" {
  name                 = local.role_name
  description          = var.role_description
  assume_role_policy   = data.aws_iam_policy_document.tfc_assume_role.json
  max_session_duration = var.max_session_duration

  tags = merge(
    {
      managed_by          = "terraform"
      tfc_organization    = var.tfc_organization_name
      tfc_workspace       = var.tfc_workspace_name
    },
    var.tags
  )
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = toset(var.policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = each.value
}
