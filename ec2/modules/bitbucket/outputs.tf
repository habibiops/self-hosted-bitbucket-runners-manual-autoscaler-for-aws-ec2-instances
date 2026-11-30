output "public_ip" {
  description = "The public IP address of the runner EC2 instance."
  value       = aws_instance.runners.public_ip
}

output "instance_id" {
  description = "The ID of the runner EC2 instance."
  value       = aws_instance.runners.id
}
