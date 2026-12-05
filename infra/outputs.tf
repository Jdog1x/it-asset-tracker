output "aws_region" {
  description = "Region the stack is deployed to."
  value       = var.aws_region
}

output "app_url" {
  description = "Public URL of the API (port 80)."
  value       = "http://${aws_eip.app.public_ip}"
}

output "instance_id" {
  description = "EC2 instance ID (use with SSM Session Manager)."
  value       = aws_instance.app.id
}

output "ecr_repository_url" {
  description = "ECR repository CI pushes to."
  value       = aws_ecr_repository.app.repository_url
}

output "db_endpoint" {
  description = "Private RDS endpoint (only reachable from the API instance)."
  value       = aws_db_instance.main.address
}

output "db_secret_arn" {
  description = "Secrets Manager secret holding the DB master credentials."
  value       = aws_secretsmanager_secret.db.arn
}

output "log_group" {
  description = "CloudWatch log group for container logs."
  value       = aws_cloudwatch_log_group.app.name
}

output "github_actions_variables" {
  description = "Set these as GitHub repository *variables* (Settings > Secrets and variables > Actions > Variables). None are secret."
  value = {
    AWS_REGION          = var.aws_region
    AWS_DEPLOY_ROLE_ARN = aws_iam_role.github_deploy.arn
    EC2_INSTANCE_ID     = aws_instance.app.id
    SSM_DEPLOY_DOCUMENT = aws_ssm_document.deploy.name
    APP_URL             = "http://${aws_eip.app.public_ip}"
  }
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms (confirm the email subscription after the first apply)."
  value       = aws_sns_topic.alarms.arn
}

output "rds_security_group_id" {
  description = "Used by the DB restore test in docs/runbook.md."
  value       = aws_security_group.rds.id
}

output "db_subnet_group" {
  description = "Used by the DB restore test in docs/runbook.md."
  value       = aws_db_subnet_group.main.name
}
