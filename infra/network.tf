# VPC with one public subnet (the API instance) and two private subnets (RDS).
# Deliberately no NAT Gateway (~$33/month): the private subnets have no internet
# route at all, which RDS doesn't need.

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # needed to resolve the RDS endpoint inside the VPC

  tags = { Name = "${local.name}-vpc" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name}-igw" }
}

# ---- Public subnet (AZ a) ----

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1) # 10.20.1.0/24
  availability_zone       = local.azs[0]
  map_public_ip_on_launch = true

  tags = { Name = "${local.name}-public-a", Tier = "public" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${local.name}-public-rt" }
}

# The only explicit route table association: just the public subnet
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# ---- Private subnets (AZ a and b) ----
# No association: they use the VPC's main route table, which only has the local
# VPC route, so nothing in them can reach or be reached from the internet.

resource "aws_subnet" "private" {
  count = 2

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 11 + count.index) # 10.20.11.0/24, 10.20.12.0/24
  availability_zone = local.azs[count.index]

  tags = { Name = "${local.name}-private-${substr(local.azs[count.index], -1, 1)}", Tier = "private" }
}

# Strip all rules from the VPC's default security group so nothing uses it by accident
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name}-default-locked" }
}
