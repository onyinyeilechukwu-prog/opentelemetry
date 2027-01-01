# Name and size of the environment

variable "name" {
  description = "Name used for the cluster and its resources, e.g. otel-design-test"
  type        = string
}

variable "vpc_cidr" {
  description = "IP range of the VPC, e.g. 10.3.0.0/16"
  type        = string
}

variable "azs" {
  description = "The two availability zones to use"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.37"
}

variable "instance_type" {
  description = "Worker node type (m7i-flex.large is the largest free plan type)"
  type        = string
  default     = "m7i-flex.large"
}

variable "node_desired" {
  description = "Number of worker nodes to start with"
  type        = number
}

variable "node_min" {
  description = "Fewest worker nodes"
  type        = number
}

variable "node_max" {
  description = "Most worker nodes (used once a node autoscaler is installed)"
  type        = number
}

# Access

variable "admin_cidr" {
  description = "Your IP as x.x.x.x/32: the only address allowed to reach the API server from the internet"
  type        = string
  sensitive   = true
}

variable "admin_principal_arn" {
  description = "IAM user or role that gets cluster admin through kubectl"
  type        = string
}

variable "pipeline_principal_arn" {
  description = "IAM role the release pipeline uses (the Terraform apply role); gets cluster admin so it can install Argo CD"
  type        = string
}

# Design options

variable "nat_mode" {
  description = "How the private subnets reach the internet: single = one NAT gateway (staging), per_az = one NAT gateway per zone (Option A, Option B), none = no NAT gateway (fully private; not used in this project)"
  type        = string
  default     = "single"

  validation {
    condition     = contains(["single", "per_az", "none"], var.nat_mode)
    error_message = "nat_mode must be single, per_az or none."
  }
}

variable "enable_interface_endpoints" {
  description = "true = private interface endpoints to AWS services (EC2, ECR, STS, CloudWatch Logs, EKS Auth, Elastic Load Balancing) in each zone (Option B)"
  type        = bool
  default     = false
}

variable "create_test_alb" {
  description = "true = a placeholder load balancer, only for the design test (normally the load balancer controller creates it)"
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "Days to keep control plane and flow logs"
  type        = number
  default     = 7
}

# Domain and HTTPS certificate

variable "hosted_zone_name" {
  description = "Route 53 hosted zone that holds the domain"
  type        = string
  default     = "onyinyeilechukwu.com"
}

variable "domain_name" {
  description = "Main address of this environment, e.g. staging.onyinyeilechukwu.com (null = no certificate)"
  type        = string
  default     = null
}

variable "subject_alternative_names" {
  description = "Extra addresses on the same certificate, e.g. www.onyinyeilechukwu.com"
  type        = list(string)
  default     = []
}

# Cluster add-ons and pod permissions

variable "enable_controllers" {
  description = "true = Pod Identity plus the IAM roles for the load balancer controller and ExternalDNS (needed to run the shop)"
  type        = bool
  default     = false
}

variable "enable_cluster_autoscaler" {
  description = "true = IAM role for the Cluster Autoscaler, so it can grow and shrink the node group between node_min and node_max"
  type        = bool
  default     = false
}

variable "enable_network_policy" {
  description = "true = VPC CNI add-on with network policy enforcement on, so NetworkPolicies work"
  type        = bool
  default     = false
}
