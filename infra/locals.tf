data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

locals {
  name = "${var.project_name}-${var.environment}"

  # Two AZs: RDS needs a subnet group spanning at least two
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}
