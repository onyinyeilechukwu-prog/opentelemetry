# Interface endpoints (Option B): private network cards in each zone's private subnet that
# connect straight to AWS services, so that traffic never goes through a NAT gateway or the internet.
# Each one costs about $0.01 per hour per zone, plus $0.01 per GB.

locals {
  interface_endpoint_services = var.enable_interface_endpoints ? toset([
    "ec2",                  # VPC CNI gives pods IP addresses (EC2 API)
    "ecr.api",              # ECR: find which image to pull
    "ecr.dkr",              # ECR: download the image (its layers come through the S3 endpoint)
    "sts",                  # Temporary AWS credentials
    "logs",                 # CloudWatch Logs
    "eks-auth",             # Pod Identity: gives pods their AWS permissions
    "elasticloadbalancing", # Load balancer controller creates load balancers
  ]) : toset([])
}

resource "aws_security_group" "endpoints" {
  count = var.enable_interface_endpoints ? 1 : 0

  name        = "${var.name}-endpoints"
  description = "Interface endpoints: HTTPS from inside the VPC only"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "HTTPS from the VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }
}

resource "aws_vpc_endpoint" "interface" {
  for_each = local.interface_endpoint_services

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${data.aws_region.current.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = aws_subnet.private[*].id
  security_group_ids  = [aws_security_group.endpoints[0].id]
  private_dns_enabled = true

  tags = { Name = "${var.name}-${each.value}" }
}
