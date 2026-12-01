variable "prefix" {
  description = "Prefix to be assigned to all created resources."
  type        = string
  default     = "bitbucket-runners"
}

variable "instance_ami" {
  description = "AMI ID for the runner EC2 instance."
  type        = string
  default     = "ami-0da1f66573556d917" # debian-13-amd64-20260316-2418
}

variable "instance_type" {
  description = "EC2 instance type for the runners."
  type        = string
  default     = "t2.xlarge"
}

variable "vpc_id" {
  description = "ID of the VPC for the runner instance."
  type        = string
}

variable "subnet_id" {
  description = "ID of the subnet for the runner instance."
  type        = string
}

variable "key_name" {
  description = "Name of the EC2 key pair for the runner instance."
  type        = string
}

variable "volume_size" {
  description = "Size of the runner instance root EBS volume in GiB."
  type        = number
  default     = 200
}

variable "volume_type" {
  description = "EBS volume type for the runner instance root volume."
  type        = string
  default     = "gp3"
}

variable "retention_in_days" {
  description = "CloudWatch log group retention period in days."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags to be assigned to all resources."
  type        = map(string)
  default     = { "Terraform" = "true" }
}

variable "user_data_replace_on_change" {
  description = "Replace the EC2 instance after changing user data so bootstrap runs again?"
  type        = bool
  default     = true
}

variable "user_data_template" {
  description = <<-EOT
    Bootstrap settings for the runner instance:
    HOME_DIR is the home directory used by the bootstrap script.
    WORKSPACE is the Bitbucket workspace identifier.
    AWS_REGION is the AWS region containing the secret.
    SECRET_ID is the Secrets Manager secret name or ARN.
    RUNNER_COUNT is the number of runners to start.
    RUNNER_NAME optionally sets the runner name.
    RUNNER_LABELS optionally sets the runner labels.
    DEBUG optionally controls debug output.
    INSTALL_SSM optionally installs the Amazon SSM agent doe Debian x86_64.
  EOT
  type = object({
    HOME_DIR                  = string
    WORKSPACE                 = string
    AWS_REGION                = string
    SECRET_ID                 = string
    RUNNER_COUNT              = number
    RUNNER_NAME               = optional(string, "ec2")
    RUNNER_LABELS             = optional(list(string), ["aws", "ec2"])
    DEBUG                     = optional(number, 0)
    INSTALL_SSM_DEBIAN_x86_64 = optional(bool, true)
  })
}
