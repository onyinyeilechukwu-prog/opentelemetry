output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "nat_gateway_count" {
  value = local.nat_count
}

output "connect_kubectl" {
  description = "Command to connect kubectl to this cluster"
  value       = "aws eks update-kubeconfig --region ${data.aws_region.current.region} --name ${aws_eks_cluster.this.name}"
}

output "test_alb_dns" {
  description = "Address of the design test load balancer (only when create_test_alb is true)"
  value       = var.create_test_alb ? aws_lb.test[0].dns_name : null
}

output "interface_endpoints" {
  description = "AWS services reached through interface endpoints (Option B)"
  value       = sort(keys(aws_vpc_endpoint.interface))
}

output "certificate_arn" {
  description = "HTTPS certificate for the Ingress (null when no domain is set)"
  value       = var.domain_name != null ? aws_acm_certificate_validation.this[0].certificate_arn : null
}
