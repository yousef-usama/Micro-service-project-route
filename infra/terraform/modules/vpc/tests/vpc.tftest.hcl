mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "eu-north-1" }
  }
}

variables {
  name               = "test"
  cidr               = "10.20.0.0/16"
  availability_zones = ["eu-north-1a", "eu-north-1b"]
}

run "network_layout" {
  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.private) == 2
    error_message = "Expected two public and two private subnets."
  }
  assert {
    condition     = length(distinct(concat([for s in aws_subnet.public : s.cidr_block], [for s in aws_subnet.private : s.cidr_block]))) == 4
    error_message = "Subnet ranges must not overlap."
  }
  assert {
    condition     = alltrue([for s in aws_subnet.public : !s.map_public_ip_on_launch])
    error_message = "No subnet may hand out public addresses."
  }
  assert {
    condition     = alltrue([for s in aws_subnet.public : s.tags["kubernetes.io/role/elb"] == "1"])
    error_message = "The load balancer controller cannot find untagged public subnets."
  }
}

run "routing" {
  assert {
    condition     = aws_nat_gateway.this.subnet_id == aws_subnet.public["eu-north-1a"].id
    error_message = "The NAT gateway must be in the nodes' zone, in a public subnet."
  }
  assert {
    condition     = aws_route.private_nat.nat_gateway_id == aws_nat_gateway.this.id && aws_route.private_nat.gateway_id == null
    error_message = "Private subnets must reach the internet through NAT only."
  }
  assert {
    condition     = alltrue([for a in aws_route_table_association.private : a.route_table_id == aws_route_table.private.id])
    error_message = "Private subnets must use the private route table."
  }
}

run "rejects_one_zone" {
  command = plan
  variables {
    availability_zones = ["eu-north-1a", "eu-north-1a"]
  }
  expect_failures = [var.availability_zones]
}
