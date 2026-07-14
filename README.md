# module-tfc-oidc-aws

**Terraform module that creates an IAM role for HCP Terraform dynamic credentials on AWS.** Eliminates static AWS credentials from HCP Terraform workspaces — each run receives a short-lived token via OIDC, scoped to a single workspace.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.9.0-7A3FF2?logo=terraform&logoColor=white)
![Provider](https://img.shields.io/badge/hashicorp%2Faws-~%3E6.0-1F6FEB)
![Version](https://img.shields.io/badge/latest-v1.0.0-2EA043)
![Registry](https://img.shields.io/badge/HCP%20Terraform-private%20registry-7A3FF2)

## At a Glance

| What | Detail |
|---|---|
| Registry source | `app.terraform.io/crenaud-org/tfc-oidc-aws/aws` |
| Version constraint | `~> 1.0` |
| Provider | `hashicorp/aws ~> 6.0` |
| Creates | `aws_iam_role`, `aws_iam_role_policy_attachment` (one per policy) |
| Prerequisite | `aws_iam_openid_connect_provider` for `app.terraform.io` — created once per AWS account in `aws-oidc.tf` |

## How It Works

```
HCP Terraform run starts
  │
  ▼
HCP Terraform mints a short-lived JWT
  (iss: https://app.terraform.io,
   sub: organization:<org>:project:<project>:workspace:<workspace>:run_phase:<plan|apply>)
  │
  ▼
AWS STS AssumeRoleWithWebIdentity
  (validates JWT against the IAM OIDC provider registered for app.terraform.io)
  │
  ▼
Temporary credentials injected as TFC_AWS_* env vars into the run
  │
  ▼
AWS provider picks them up automatically — no credentials configured in provider block
```

No `doormat aws tf-push`. No static keys. Credentials expire after each run phase (≤1 hour).

## Prerequisites

1. An `aws_iam_openid_connect_provider` for `https://app.terraform.io` must exist in the target AWS account. Create it **once per account** in your platform workspace:

```hcl
# aws-oidc.tf — one per AWS account, not one per workspace
resource "aws_iam_openid_connect_provider" "tfc" {
  url            = "https://app.terraform.io"
  client_id_list = ["aws.workload.identity"]
  # AWS validates against its own trusted CA list for app.terraform.io
  # thumbprint_list is optional but included for auditability
  thumbprint_list = ["9e99a48a9960b14926bb7f3b02e22da2b0ab7280"]
}
```

2. The AWS provider must be configured in the calling workspace (platform-control-workspace):

```hcl
provider "aws" {
  region = "us-east-1"
  # Credentials injected from the AWS global variable set
  # (bootstrapped once via doormat, then self-sustaining via dynamic credentials)
}
```

## Quick Start

```hcl
# workspace-my-app-dev.tf

module "my-app-dev-aws-auth" {
  source  = "app.terraform.io/crenaud-org/tfc-oidc-aws/aws"
  version = "~> 1.0"

  tfc_organization_name = "crenaud-org"
  tfc_workspace_name    = "my-app-dev"
  oidc_provider_arn     = aws_iam_openid_connect_provider.tfc.arn

  policy_arns = [
    "arn:aws:iam::aws:policy/ReadOnlyAccess",
  ]

  tags = {
    environment = "dev"
    workspace   = "my-app-dev"
  }
}

module "my-app-dev" {
  source  = "app.terraform.io/crenaud-org/workspace-management/tfe"
  version = "~> 1.4"

  # ... other workspace config ...

  variable_set_environment_variables = [
    { key = "TFC_AWS_PROVIDER_AUTH", value = "true" },
    { key = "TFC_AWS_RUN_ROLE_ARN",  value = module.my-app-dev-aws-auth.role_arn },
    { key = "AWS_REGION",            value = "us-east-1" },
  ]
}
```

In the downstream workspace's Terraform config, no AWS credentials are needed:

```hcl
# No credentials — HCP Terraform injects them automatically
provider "aws" {
  region = var.aws_region
}
```

## Permissions Design

Pick policies based on what the workspace actually does:

| Workspace type | Recommended policies |
|---|---|
| Vault on EC2 (lab/dev) | `arn:aws:iam::aws:policy/AdministratorAccess` |
| Networking (VPC, subnets) | `arn:aws:iam::aws:policy/AmazonVPCFullAccess` |
| Compute only | `arn:aws:iam::aws:policy/AmazonEC2FullAccess` |
| Read-only audit | `arn:aws:iam::aws:policy/ReadOnlyAccess` |
| Custom least-privilege | Your own `aws_iam_policy` ARN |

> [!IMPORTANT]
> One module call = one workspace. The trust policy `sub` condition is scoped to the exact workspace name — no wildcards. This limits blast radius: a compromised workspace token can only assume its own role.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `tfc_organization_name` | HCP Terraform organization name | `string` | — | yes |
| `tfc_workspace_name` | Exact workspace name (no wildcards) | `string` | — | yes |
| `oidc_provider_arn` | ARN of the `aws_iam_openid_connect_provider` for `app.terraform.io` | `string` | — | yes |
| `tfc_project_name` | HCP Terraform project name. Use `*` to allow any project | `string` | `"*"` | no |
| `role_name` | IAM role name. Defaults to `hcp-tfc-<workspace_name>` | `string` | `null` | no |
| `role_description` | IAM role description | `string` | `"Assumed by HCP Terraform..."` | no |
| `max_session_duration` | Role session duration in seconds (3600–43200) | `number` | `3600` | no |
| `policy_arns` | Managed IAM policy ARNs to attach | `list(string)` | `[]` | no |
| `tags` | Tags to apply to the IAM role | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|---|---|
| `role_arn` | ARN of the created IAM role — use as `TFC_AWS_RUN_ROLE_ARN` |
| `role_name` | Name of the created IAM role |
| `tfc_env_vars` | Map of `TFC_AWS_PROVIDER_AUTH` and `TFC_AWS_RUN_ROLE_ARN` — ready to pass to `variable_set_environment_variables` |

## Import

```bash
terraform import module.my_aws_auth.aws_iam_role.this hcp-tfc-my-workspace
```

## Contributing

Open a PR against `main`. Run `terraform fmt` and `terraform validate` before submitting.

## License

MPL-2.0
