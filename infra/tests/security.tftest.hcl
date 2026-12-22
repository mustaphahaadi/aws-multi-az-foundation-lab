# Runs the whole root module against the mocked provider and checks the
# security group chain: internet -> alb -> app -> db.

mock_provider "aws" {
  source = "./tests/mocks"
}

variables {
  environment     = "test"
  container_image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/foundation/app:test"
}

run "database_accepts_only_the_app" {
  assert {
    condition     = aws_vpc_security_group_ingress_rule.db_from_app.referenced_security_group_id == aws_security_group.app.id
    error_message = "The database must allow 5432 from the app security group, referenced by ID."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.db_from_app.cidr_ipv4 == null
    error_message = "Do not open the database to a CIDR range. Anything else launched in that range would get access."
  }
}

run "app_accepts_only_the_load_balancer" {
  assert {
    condition     = aws_vpc_security_group_ingress_rule.app_from_alb.referenced_security_group_id == aws_security_group.alb.id
    error_message = "Tasks must accept traffic only from the ALB security group."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.app_from_alb.cidr_ipv4 == null
    error_message = "Do not open the app port to a CIDR range."
  }
}

run "app_egress_is_closed_down" {
  assert {
    condition = (
      aws_vpc_security_group_egress_rule.app_to_aws_apis.ip_protocol == "tcp" &&
      aws_vpc_security_group_egress_rule.app_to_aws_apis.from_port == 443 &&
      aws_vpc_security_group_egress_rule.app_to_aws_apis.to_port == 443
    )
    error_message = "Tasks only need outbound HTTPS (443) to reach AWS APIs. Allow-all egress is not least privilege."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.app_to_db.referenced_security_group_id == aws_security_group.db.id
    error_message = "The app's database egress rule should reference the database security group."
  }
}
