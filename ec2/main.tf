terraform {
  required_version = "1.17.1"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.71.0"
    }
  }
}

provider "aws" {
  region = "eu-central-1"
  allowed_account_ids = [
    "0123456789012"
  ]
}

module "ec2runners" {
  source = "./modules/bitbucket"

  key_name  = "bitbucket-runner-key"
  subnet_id = "subnet-redacted"
  vpc_id    = "vpc-redacted"

  user_data_template = {
    HOME_DIR                  = "/home/admin"
    WORKSPACE                 = "myawesomeworkspace"
    AWS_REGION                = "eu-central-1"
    SECRET_ID                 = "arn:aws:secretsmanager:eu-central-1:0123456789012:secret:bitbucket/access_token-zfEMTT"
    INSTALL_SSM_DEBIAN_x86_64 = true
    RUNNER_COUNT              = 4
    RUNNER_NAME               = "ec2"
    RUNNER_LABELS = [
      "aws", "ec2"
    ]
    DEBUG = 0
  }
}

output "public_ip" {
  value = module.ec2runners.public_ip
}

output "instance_id" {
  value = module.ec2runners.instance_id
}
