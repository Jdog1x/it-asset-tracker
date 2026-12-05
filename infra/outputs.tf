# Outputs are added as each step's resources land (VPC ID, ECR URL, instance ID, ...).

output "aws_region" {
  description = "Region the stack is deployed to."
  value       = var.aws_region
}
