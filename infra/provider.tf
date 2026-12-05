# Credentials are never set here. Locally they come from your AWS CLI profile/SSO;
# in GitHub Actions they come from OIDC (short-lived role credentials).
provider "aws" {
  region = var.aws_region

  # Tag everything so costs can be filtered by project in Cost Explorer
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Repo        = var.github_repo
    }
  }
}
