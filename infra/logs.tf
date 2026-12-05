# Container stdout/stderr, shipped by Docker's awslogs driver
resource "aws_cloudwatch_log_group" "app" {
  name              = "/${var.project_name}/${var.environment}/app"
  retention_in_days = 14
}

locals {
  metric_namespace = "ItAssetTracker"
}
