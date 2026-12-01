<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_cloudwatch_log_group.runners](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_iam_instance_profile.runners](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_policy_attachment.AmazonCloudWatchAgent](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy_attachment) | resource |
| [aws_iam_policy_attachment.AmazonSSMManagedInstanceCore](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy_attachment) | resource |
| [aws_iam_role.runners](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.runner_secret_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_instance.runners](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance) | resource |
| [aws_kms_alias.ebs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_alias.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.ebs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_kms_key.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_security_group.runners](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy_document.instance_assume_role_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_instance_ami"></a> [instance\_ami](#input\_instance\_ami) | AMI ID for the runner EC2 instance. | `string` | `"ami-0da1f66573556d917"` | no |
| <a name="input_instance_type"></a> [instance\_type](#input\_instance\_type) | EC2 instance type for the runners. | `string` | `"t2.xlarge"` | no |
| <a name="input_key_name"></a> [key\_name](#input\_key\_name) | Name of the EC2 key pair for the runner instance. | `string` | n/a | yes |
| <a name="input_prefix"></a> [prefix](#input\_prefix) | Prefix to be assigned to all created resources. | `string` | `"bitbucket-runners"` | no |
| <a name="input_retention_in_days"></a> [retention\_in\_days](#input\_retention\_in\_days) | CloudWatch log group retention period in days. | `number` | `30` | no |
| <a name="input_subnet_id"></a> [subnet\_id](#input\_subnet\_id) | ID of the subnet for the runner instance. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to be assigned to all resources. | `map(string)` | <pre>{<br/>  "Terraform": "true"<br/>}</pre> | no |
| <a name="input_user_data_replace_on_change"></a> [user\_data\_replace\_on\_change](#input\_user\_data\_replace\_on\_change) | Replace the EC2 instance after changing user data so bootstrap runs again? | `bool` | `true` | no |
| <a name="input_user_data_template"></a> [user\_data\_template](#input\_user\_data\_template) | Bootstrap settings for the runner instance:<br/>HOME\_DIR is the home directory used by the bootstrap script.<br/>WORKSPACE is the Bitbucket workspace identifier.<br/>AWS\_REGION is the AWS region containing the secret.<br/>SECRET\_ID is the Secrets Manager secret name or ARN.<br/>RUNNER\_COUNT is the number of runners to start.<br/>RUNNER\_NAME optionally sets the runner name.<br/>RUNNER\_LABELS optionally sets the runner labels.<br/>DEBUG optionally controls debug output.<br/>INSTALL\_SSM optionally installs the Amazon SSM agent doe Debian x86\_64. | <pre>object({<br/>    HOME_DIR                  = string<br/>    WORKSPACE                 = string<br/>    AWS_REGION                = string<br/>    SECRET_ID                 = string<br/>    RUNNER_COUNT              = number<br/>    RUNNER_NAME               = optional(string, "ec2")<br/>    RUNNER_LABELS             = optional(list(string), ["aws", "ec2"])<br/>    DEBUG                     = optional(number, 0)<br/>    INSTALL_SSM_DEBIAN_x86_64 = optional(bool, true)<br/>  })</pre> | n/a | yes |
| <a name="input_volume_size"></a> [volume\_size](#input\_volume\_size) | Size of the runner instance root EBS volume in GiB. | `number` | `200` | no |
| <a name="input_volume_type"></a> [volume\_type](#input\_volume\_type) | EBS volume type for the runner instance root volume. | `string` | `"gp3"` | no |
| <a name="input_vpc_id"></a> [vpc\_id](#input\_vpc\_id) | ID of the VPC for the runner instance. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_instance_id"></a> [instance\_id](#output\_instance\_id) | The ID of the runner EC2 instance. |
| <a name="output_public_ip"></a> [public\_ip](#output\_public\_ip) | The public IP address of the runner EC2 instance. |
<!-- END_TF_DOCS -->