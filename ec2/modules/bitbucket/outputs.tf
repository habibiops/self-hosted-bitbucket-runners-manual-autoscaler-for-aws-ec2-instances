output "public_ip" {
  value = aws_instance.runners.public_ip
}

output "instance_id" {
  value = aws_instance.runners.id
}