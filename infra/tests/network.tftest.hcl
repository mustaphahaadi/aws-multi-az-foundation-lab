mock_provider "aws" {
  source = "./tests/mocks"
}

variables {
  name               = "test"
  cidr               = "10.20.0.0/16"
  az_count           = 2
  single_nat_gateway = true
  enable_flow_logs   = true
}

run "three_tiers_in_every_az" {
  module {
    source = "./modules/network"
  }

  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.app) == 2 && length(aws_subnet.data) == 2
    error_message = "Each tier (public, app, data) needs one subnet per Availability Zone."
  }

  assert {
    condition     = length(distinct(concat(aws_subnet.public[*].cidr_block, aws_subnet.app[*].cidr_block, aws_subnet.data[*].cidr_block))) == 6
    error_message = "Subnet CIDR blocks must not repeat."
  }
}

run "data_tier_has_no_internet_route" {
  module {
    source = "./modules/network"
  }

  assert {
    condition     = length(aws_route_table.data.route) == 0
    error_message = "The data route table must have no routes: a database subnet should not reach the internet, even through NAT."
  }
}

run "one_shared_nat_gateway_when_asked" {
  module {
    source = "./modules/network"
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "single_nat_gateway = true should create exactly one NAT gateway."
  }
}

run "nat_gateway_per_az_for_high_availability" {
  module {
    source = "./modules/network"
  }

  variables {
    az_count           = 3
    single_nat_gateway = false
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 3
    error_message = "single_nat_gateway = false should create one NAT gateway per Availability Zone."
  }

  assert {
    condition     = length(distinct([for rt in aws_route_table.app : one(rt.route).nat_gateway_id])) == 3
    error_message = "Each AZ's app route table should point at the NAT gateway in its own AZ."
  }
}
