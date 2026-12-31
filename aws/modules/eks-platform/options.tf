# Placeholder load balancer for the design test only.
# In staging and production the AWS Load Balancer Controller creates the load balancer from the Ingress.

resource "aws_security_group" "test_alb" {
  count = var.create_test_alb ? 1 : 0

  name        = "${var.name}-test-alb"
  description = "Design test load balancer: HTTP from the internet"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "To targets inside the VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }
}

resource "aws_lb" "test" {
  count = var.create_test_alb ? 1 : 0

  name                       = "${var.name}-test"
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = aws_subnet.public[*].id
  security_groups            = [aws_security_group.test_alb[0].id]
  drop_invalid_header_fields = true
}

resource "aws_lb_listener" "test" {
  count = var.create_test_alb ? 1 : 0

  load_balancer_arn = aws_lb.test[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "${var.name}: design test"
      status_code  = "200"
    }
  }
}
