mock_provider "aws" {
  source = "./tests/mocks"
}

variables {
  name              = "test"
  region            = "us-east-1"
  subnet_ids        = ["subnet-aaaa", "subnet-bbbb"]
  security_group_id = "sg-app"
  target_group_arn  = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/test/0123456789abcdef"
  image             = "111122223333.dkr.ecr.us-east-1.amazonaws.com/foundation/app:test"
  port              = 8080
  cpu               = 256
  memory            = 512
  desired_count     = 2
  min_count         = 2
  max_count         = 4
  secrets           = { DB_PASSWORD = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db-abc123:password::" }
  secret_arns       = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:db-abc123"]
}

run "execution_role_reads_only_named_secrets" {
  module {
    source = "./modules/ecs_service"
  }

  assert {
    condition     = data.aws_iam_policy_document.read_secrets[0].statement[0].resources == toset(var.secret_arns)
    error_message = "The execution role may read only the secrets in var.secret_arns, never \"*\"."
  }
}

run "tasks_are_private_and_locked_down" {
  module {
    source = "./modules/ecs_service"
  }

  assert {
    condition     = aws_ecs_service.app.network_configuration[0].assign_public_ip == false
    error_message = "Tasks sit behind the load balancer and must not get public IPs."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.app.container_definitions)[0].readonlyRootFilesystem == true
    error_message = "Run the container with a read-only root filesystem."
  }
}

run "failed_deploys_roll_back" {
  module {
    source = "./modules/ecs_service"
  }

  assert {
    condition     = aws_ecs_service.app.deployment_circuit_breaker[0].enable && aws_ecs_service.app.deployment_circuit_breaker[0].rollback
    error_message = "Enable the deployment circuit breaker with rollback so a bad release reverts by itself."
  }

  assert {
    condition     = aws_ecs_service.app.deployment_minimum_healthy_percent == 100
    error_message = "Keep 100% of desired capacity healthy during a deployment."
  }
}
