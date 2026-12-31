# Cluster add-ons and the AWS permissions some pods need (through Pod Identity)

# ---------- VPC CNI with network policy enforcement ----------
# The VPC CNI gives pods their IP addresses; with enableNetworkPolicy it also enforces NetworkPolicies.

resource "aws_eks_addon" "vpc_cni" {
  count = var.enable_network_policy ? 1 : 0

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "vpc-cni"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  configuration_values = jsonencode({
    enableNetworkPolicy = "true"
  })
}

# ---------- Pod Identity agent ----------
# Hands each chosen pod the IAM role linked to its service account.

resource "aws_eks_addon" "pod_identity" {
  count = var.enable_controllers || var.enable_cluster_autoscaler ? 1 : 0

  cluster_name = aws_eks_cluster.this.name
  addon_name   = "eks-pod-identity-agent"

  depends_on = [aws_eks_node_group.this]
}

locals {
  # Trust policy shared by every Pod Identity role
  pod_identity_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "pods.eks.amazonaws.com" }
        Action    = ["sts:AssumeRole", "sts:TagSession"]
      }
    ]
  })
}

# ---------- AWS Load Balancer Controller ----------
# Creates the load balancer from the Ingress. Policy: the official v3.8.0 file.

resource "aws_iam_policy" "lb_controller" {
  count = var.enable_controllers ? 1 : 0

  name   = "${var.name}-lb-controller"
  policy = file("${path.module}/lb-controller-policy.json")
}

resource "aws_iam_role" "lb_controller" {
  count = var.enable_controllers ? 1 : 0

  name               = "${var.name}-lb-controller"
  assume_role_policy = local.pod_identity_trust
}

resource "aws_iam_role_policy_attachment" "lb_controller" {
  count = var.enable_controllers ? 1 : 0

  role       = aws_iam_role.lb_controller[0].name
  policy_arn = aws_iam_policy.lb_controller[0].arn
}

resource "aws_eks_pod_identity_association" "lb_controller" {
  count = var.enable_controllers ? 1 : 0

  cluster_name    = aws_eks_cluster.this.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lb_controller[0].arn
}

# ---------- ExternalDNS ----------
# Writes the domain's records in Route 53, pointing them at the load balancer. Only this one zone.

resource "aws_iam_role" "external_dns" {
  count = var.enable_controllers ? 1 : 0

  name               = "${var.name}-external-dns"
  assume_role_policy = local.pod_identity_trust
}

resource "aws_iam_role_policy" "external_dns" {
  count = var.enable_controllers ? 1 : 0

  name = "route53-records"
  role = aws_iam_role.external_dns[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "route53:ChangeResourceRecordSets"
        Resource = data.aws_route53_zone.this[0].arn
      },
      {
        Effect   = "Allow"
        Action   = ["route53:ListHostedZones", "route53:ListResourceRecordSets", "route53:ListTagsForResources"]
        Resource = "*"
      }
    ]
  })
}

resource "aws_eks_pod_identity_association" "external_dns" {
  count = var.enable_controllers ? 1 : 0

  cluster_name    = aws_eks_cluster.this.name
  namespace       = "external-dns"
  service_account = "external-dns"
  role_arn        = aws_iam_role.external_dns[0].arn
}

# ---------- Cluster Autoscaler ----------
# Adds a node when pods cannot fit, removes one when it is empty, between node_min and node_max.
# It may only change node groups tagged as belonging to this cluster.

resource "aws_iam_role" "cluster_autoscaler" {
  count = var.enable_cluster_autoscaler ? 1 : 0

  name               = "${var.name}-cluster-autoscaler"
  assume_role_policy = local.pod_identity_trust
}

resource "aws_iam_role_policy" "cluster_autoscaler" {
  count = var.enable_cluster_autoscaler ? 1 : 0

  name = "scale-node-group"
  role = aws_iam_role.cluster_autoscaler[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeAutoScalingInstances",
          "autoscaling:DescribeLaunchConfigurations",
          "autoscaling:DescribeScalingActivities",
          "autoscaling:DescribeTags",
          "ec2:DescribeImages",
          "ec2:DescribeInstanceTypes",
          "ec2:DescribeLaunchTemplateVersions",
          "ec2:GetInstanceTypesFromInstanceRequirements",
          "eks:DescribeNodegroup"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "autoscaling:SetDesiredCapacity",
          "autoscaling:TerminateInstanceInAutoScalingGroup"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:ResourceTag/k8s.io/cluster-autoscaler/${var.name}" = "owned"
          }
        }
      }
    ]
  })
}

resource "aws_eks_pod_identity_association" "cluster_autoscaler" {
  count = var.enable_cluster_autoscaler ? 1 : 0

  cluster_name    = aws_eks_cluster.this.name
  namespace       = "kube-system"
  service_account = "cluster-autoscaler"
  role_arn        = aws_iam_role.cluster_autoscaler[0].arn
}
