# Alarms -> SNS -> email. Five alarms (instance health x2, app health x2, DB storage).
# The SNS topic uses no KMS key on purpose: CloudWatch can't publish to a topic encrypted
# with the AWS-managed SNS key, and the messages contain nothing sensitive.

resource "aws_sns_topic" "alarms" {
  name = "${local.name}-alarms"
}

# AWS emails a confirmation link after apply; alarms aren't delivered until it's clicked
resource "aws_sns_topic_subscription" "alarm_email" {
  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

locals {
  alarm_actions = [aws_sns_topic.alarms.arn]
}

# ---- EC2 status checks (free 1-minute metrics) ----

# AWS-side hardware/host problem: auto-recover the instance onto healthy hardware
# (same instance ID, IP and EBS volume) and notify
resource "aws_cloudwatch_metric_alarm" "ec2_system_check" {
  alarm_name          = "${local.name}-ec2-system-status-check"
  alarm_description   = "EC2 system status check failed (AWS host problem). Auto-recovering the instance."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "missing"

  alarm_actions = concat(local.alarm_actions, ["arn:aws:automate:${var.aws_region}:ec2:recover"])
  ok_actions    = local.alarm_actions
}

# OS-level problem (out of memory, kernel, networking config): notify
resource "aws_cloudwatch_metric_alarm" "ec2_instance_check" {
  alarm_name          = "${local.name}-ec2-instance-status-check"
  alarm_description   = "EC2 instance status check failed (OS problem). See docs/runbook.md."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_Instance"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "missing"

  alarm_actions = local.alarm_actions
  ok_actions    = local.alarm_actions
}

# ---- App health (custom metrics from report-health.sh, every minute) ----
# Missing data counts as unhealthy: if the instance or the reporter dies, the alarm fires.

resource "aws_cloudwatch_metric_alarm" "app_health" {
  alarm_name          = "${local.name}-api-health"
  alarm_description   = "GET /health has not returned 200 for 3 minutes. See docs/runbook.md."
  namespace           = local.metric_namespace
  metric_name         = "HealthOK"
  dimensions          = { Environment = var.environment }
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"

  alarm_actions = local.alarm_actions
  ok_actions    = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "app_db_health" {
  alarm_name          = "${local.name}-api-db-health"
  alarm_description   = "GET /health/db has not returned 200 for 3 minutes (API can't reach Postgres). See docs/runbook.md."
  namespace           = local.metric_namespace
  metric_name         = "HealthDbOK"
  dimensions          = { Environment = var.environment }
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"

  alarm_actions = local.alarm_actions
  ok_actions    = local.alarm_actions
}

# ---- RDS ----

resource "aws_cloudwatch_metric_alarm" "rds_free_storage" {
  alarm_name          = "${local.name}-rds-free-storage-low"
  alarm_description   = "RDS free storage below 2 GiB of the 20 GB cap (autoscaling is off by design)."
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  dimensions          = { DBInstanceIdentifier = aws_db_instance.main.identifier }
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 2 * 1024 * 1024 * 1024
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "missing"

  alarm_actions = local.alarm_actions
  ok_actions    = local.alarm_actions
}
