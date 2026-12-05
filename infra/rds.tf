# Private PostgreSQL 17 on the smallest instance class, single-AZ, 20 GB, encrypted.

resource "aws_db_subnet_group" "main" {
  name        = "${local.name}-db"
  description = "Private subnets for ${local.name} RDS"
  subnet_ids  = aws_subnet.private[*].id

  tags = { Name = "${local.name}-db" }
}

resource "aws_db_instance" "main" {
  identifier = "${local.name}-postgres"

  engine         = "postgres"
  engine_version = "17" # latest 17.x; minor versions upgrade in the maintenance window
  instance_class = var.db_instance_class

  allocated_storage = var.db_allocated_storage
  # max_allocated_storage is left unset, so storage autoscaling stays off (hard 20 GB cap)
  storage_type      = "gp3"
  storage_encrypted = true # AWS-managed KMS key (aws/rds), no extra cost

  db_name  = var.db_name
  username = var.db_username

  # Write-only: sent to AWS, never saved in state (see secrets.tf)
  password_wo         = ephemeral.random_password.db.result
  password_wo_version = var.db_password_version

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  multi_az               = false # single-AZ keeps cost down; Multi-AZ doubles it

  backup_retention_period = var.db_backup_retention_days
  backup_window           = "08:00-08:30" # UTC, about 3-4 AM US Eastern
  maintenance_window      = "sun:09:00-sun:09:30"
  copy_tags_to_snapshot   = true

  auto_minor_version_upgrade   = true
  performance_insights_enabled = false
  monitoring_interval          = 0 # no Enhanced Monitoring (extra cost)

  # Dev stack: `terraform destroy` should leave nothing behind that costs money.
  # In production: deletion_protection = true and keep a final snapshot.
  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true

  tags = { Name = "${local.name}-postgres" }
}
