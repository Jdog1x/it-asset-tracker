# ---- API instance ----

resource "aws_security_group" "api" {
  name        = "${local.name}-api"
  description = "IT Asset Tracker API: HTTP in, all out. No SSH (Session Manager is used instead)."
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name}-api" }
}

resource "aws_vpc_security_group_ingress_rule" "api_http" {
  for_each = toset(["80", "8000"])

  security_group_id = aws_security_group.api.id
  description       = "HTTP to the API on port ${each.key}"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = tonumber(each.key)
  to_port           = tonumber(each.key)
}

# Outbound is needed for ECR, Secrets Manager, SSM, CloudWatch and OS packages
# (reached over the internet gateway because there's no NAT or VPC endpoints)
resource "aws_vpc_security_group_egress_rule" "api_all" {
  security_group_id = aws_security_group.api.id
  description       = "All outbound"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# ---- RDS ----
# Postgres is only reachable from the API security group. No egress rules at all
# (Terraform removes AWS's default allow-all egress rule).

resource "aws_security_group" "rds" {
  name        = "${local.name}-rds"
  description = "IT Asset Tracker Postgres: 5432 from the API security group only."
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name}-rds" }
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_api" {
  security_group_id            = aws_security_group.rds.id
  description                  = "Postgres from the API instance"
  referenced_security_group_id = aws_security_group.api.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
