# ---- General ----

variable "aws_region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-east-2"
}

variable "project_name" {
  description = "Used as a name prefix and in tags."
  type        = string
  default     = "it-asset-tracker"
}

variable "environment" {
  description = "Environment name (only dev for this project)."
  type        = string
  default     = "dev"
}

variable "github_repo" {
  description = "GitHub owner/repo allowed to deploy via OIDC (main branch only)."
  type        = string
  default     = "Jdog1x/it-asset-tracker"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github_repo))
    error_message = "github_repo must look like owner/repo."
  }
}

variable "create_github_oidc_provider" {
  description = <<-EOT
    An AWS account can hold only one OIDC provider for token.actions.githubusercontent.com.
    false (default): look up the one the cloud-security-scanner stack created.
    true: create it here (only when no other stack in the account has it).
  EOT
  type        = bool
  default     = false
}

variable "github_repo_immutable" {
  description = <<-EOT
    The repo as GitHub's newer OIDC subject claim names it: owner@owner_id/repo@repo_id.
    The numeric IDs mean a deleted-and-recreated repo with the same name can't match.
    Set to "" to trust only the plain owner/repo form.
  EOT
  type        = string
  default     = "Jdog1x@219741014/it-asset-tracker@1483105547"
}

# ---- Network (Step 2) ----

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.20.0.0/16"
}

# ---- Compute (Step 4) ----

variable "ec2_instance_type" {
  description = "EC2 size. t3.micro is x86, matching the amd64 image CI builds."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t3.micro", "t3.nano", "t2.micro"], var.ec2_instance_type)
    error_message = "Keep EC2 to a micro/nano size to stay within budget."
  }
}

# ---- Database (Step 3) ----

variable "db_instance_class" {
  description = "RDS instance class (smallest available)."
  type        = string
  default     = "db.t4g.micro"

  validation {
    condition     = contains(["db.t4g.micro", "db.t3.micro"], var.db_instance_class)
    error_message = "Keep RDS to a micro class to stay within budget."
  }
}

variable "db_allocated_storage" {
  description = "RDS storage in GB (capped at 20)."
  type        = number
  default     = 20

  validation {
    condition     = var.db_allocated_storage == 20
    error_message = "RDS storage must be exactly 20 GB (the gp storage minimum and our cap)."
  }
}

variable "db_name" {
  description = "Initial database name (matches POSTGRES_DB in the app)."
  type        = string
  default     = "asset_tracker"
}

variable "db_username" {
  description = "RDS master username (matches POSTGRES_USER). The password is generated, never set here."
  type        = string
  default     = "tracker"
}

# ---- Monitoring (Step 6) ----

variable "alarm_email" {
  description = "Email address subscribed to the SNS alarm topic. Set it in terraform.tfvars (gitignored)."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alarm_email))
    error_message = "alarm_email must be a valid email address."
  }
}

variable "db_backup_retention_days" {
  description = "Days of RDS automated backups (point-in-time restore window). AWS Free plan accounts allow at most 1."
  type        = number
  default     = 7
}

variable "db_password_version" {
  description = "Bump this (1 -> 2 -> ...) and apply to rotate the DB password. See docs/runbook.md."
  type        = number
  default     = 1
}
