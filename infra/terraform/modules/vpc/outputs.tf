output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs by zone."
  value       = { for zone, subnet in aws_subnet.public : zone => subnet.id }
}

output "private_subnet_ids" {
  description = "Private subnet IDs by zone."
  value       = { for zone, subnet in aws_subnet.private : zone => subnet.id }

  # Nodes need the way out before they start.
  depends_on = [aws_route.private_nat, aws_route_table_association.private]
}

output "public_subnet_cidrs" {
  description = "Address ranges the load balancer uses. The gateway's NetworkPolicy allows them."
  value       = [for zone in var.availability_zones : aws_subnet.public[zone].cidr_block]
}
