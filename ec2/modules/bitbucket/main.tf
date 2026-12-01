data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  log_group_name = "${var.prefix}-logs"
  aws_partition  = data.aws_partition.current.partition
  account_id     = data.aws_caller_identity.current.account_id
  region         = data.aws_region.current.region
}
########################################################################################################################
# KMS
########################################################################################################################
resource "aws_kms_key" "ebs" {
  description         = "EC2 EBS volume encryption."
  enable_key_rotation = true
  tags                = var.tags
}

resource "aws_kms_alias" "ebs" {
  name          = "alias/${var.prefix}/ebs"
  target_key_id = aws_kms_key.ebs.arn
}

resource "aws_kms_key" "logs" {
  description         = "CW logs encryption."
  enable_key_rotation = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnableIAMUserPermissions"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.aws_partition}:iam::${local.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowCloudWatchLogs"
        Effect    = "Allow"
        Principal = { Service = "logs.${local.region}.${data.aws_partition.current.dns_suffix}" }
        Action = [
          "kms:Encrypt*",
          "kms:Decrypt*",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*",
        ]
        Resource = "*"
        Condition = {
          ArnEquals = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:${local.aws_partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}"
          }
        }
      },
    ]
  })
  tags = var.tags
}

resource "aws_kms_alias" "logs" {
  name          = "alias/${var.prefix}/logs"
  target_key_id = aws_kms_key.logs.arn
}

########################################################################################################################
# CW
########################################################################################################################
resource "aws_cloudwatch_log_group" "runners" {
  name              = local.log_group_name
  retention_in_days = var.retention_in_days
  kms_key_id        = aws_kms_key.logs.arn
  tags              = var.tags
}

########################################################################################################################
# SG
########################################################################################################################
resource "aws_security_group" "runners" {
  name        = "${var.prefix}-sg"
  description = "Allow all egress traffic from bitbucket runners"
  vpc_id      = var.vpc_id

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = merge(var.tags,
    {
      Name = "${var.prefix}-sg"
  })
}

########################################################################################################################
# IAM
########################################################################################################################
data "aws_iam_policy_document" "instance_assume_role_policy" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "runners" {
  name               = "${var.prefix}-role"
  assume_role_policy = data.aws_iam_policy_document.instance_assume_role_policy.json
  tags               = var.tags
}

# Permissions required to use AmazonCloudWatchAgent on servers
resource "aws_iam_policy_attachment" "AmazonCloudWatchAgent" {
  name       = "AmazonCloudWatchAgent"
  policy_arn = "arn:${local.aws_partition}:iam::aws:policy/CloudWatchAgentServerPolicy"
  roles      = [aws_iam_role.runners.name]
}

# The policy for Amazon EC2 Role to enable AWS Systems Manager service core functionality.
resource "aws_iam_policy_attachment" "AmazonSSMManagedInstanceCore" {
  name       = "AmazonSSMManagedInstanceCore"
  policy_arn = "arn:${local.aws_partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
  roles      = [aws_iam_role.runners.name]
}

resource "aws_iam_role_policy" "runner_secret_read" {
  name = "${var.prefix}-secret-read"
  role = aws_iam_role.runners.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadRunnerAccessToken"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [var.user_data_template.SECRET_ID]
    }]
  })
}

resource "aws_iam_instance_profile" "runners" {
  name = "${var.prefix}-runners"
  role = aws_iam_role.runners.name
  tags = var.tags
}

########################################################################################################################
# EC2
########################################################################################################################
resource "aws_instance" "runners" {
  ami                    = var.instance_ami
  instance_type          = var.instance_type
  iam_instance_profile   = aws_iam_instance_profile.runners.name
  subnet_id              = var.subnet_id
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.runners.id]

  user_data = templatefile("${path.module}/user_data/bitbucket-runner-linux-template.sh", {
    user_data_template = var.user_data_template
  })

  user_data_replace_on_change = var.user_data_replace_on_change

  root_block_device {
    volume_size = var.volume_size
    volume_type = var.volume_type
    encrypted   = true
    kms_key_id  = aws_kms_key.ebs.arn
  }

  depends_on = [
    aws_iam_role_policy.runner_secret_read,
    aws_iam_policy_attachment.AmazonCloudWatchAgent,
    aws_iam_policy_attachment.AmazonSSMManagedInstanceCore,
  ]

  tags = merge(var.tags,
    {
      Name = "${var.prefix}-ec2"
  })
}
