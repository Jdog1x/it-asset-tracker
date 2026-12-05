# One small Amazon Linux 2023 instance in the public subnet running the API in Docker.
# No SSH key and no port 22: shell access is through SSM Session Manager.

data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_instance" "app" {
  ami                    = nonsensitive(data.aws_ssm_parameter.al2023_ami.value)
  instance_type          = var.ec2_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.api.id]
  iam_instance_profile   = aws_iam_instance_profile.instance.name

  associate_public_ip_address = true # needed at boot, before the Elastic IP attaches

  user_data = templatefile("${path.module}/templates/user_data.sh.tftpl", {
    region           = var.aws_region
    repo_url         = aws_ecr_repository.app.repository_url
    secret_arn       = aws_secretsmanager_secret.db.arn
    db_host          = aws_db_instance.main.address
    db_port          = aws_db_instance.main.port
    db_name          = var.db_name
    log_group        = aws_cloudwatch_log_group.app.name
    metric_namespace = local.metric_namespace
    environment      = var.environment
    deploy_script    = replace(file("${path.module}/scripts/deploy-app.sh"), "\r", "")
    health_script    = replace(file("${path.module}/scripts/report-health.sh"), "\r", "")
  })
  # A changed boot script means a new instance (the Elastic IP moves with it)
  user_data_replace_on_change = true

  # "standard" credits: if the CPU runs hot it slows down instead of billing extra
  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1          # containers can't reach the instance's credentials
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = { Name = "${local.name}-api" }

  lifecycle {
    # Don't replace the instance every time AWS publishes a newer AMI
    ignore_changes = [ami]
  }

  depends_on = [
    aws_internet_gateway.main,
    aws_secretsmanager_secret_version.db, # secret must hold a value before first boot reads it
    aws_iam_role_policy.instance,
  ]
}

# Stable public address that survives instance replacement (same price as the
# public IPv4 an instance would get anyway)
resource "aws_eip" "app" {
  domain   = "vpc"
  instance = aws_instance.app.id

  tags = { Name = "${local.name}-api" }

  depends_on = [aws_internet_gateway.main]
}
