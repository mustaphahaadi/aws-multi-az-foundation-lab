locals {
  name = "${var.project}-${var.environment}"
}

module "network" {
  source = "./modules/network"

  name               = local.name
  cidr               = var.vpc_cidr
  az_count           = var.az_count
  single_nat_gateway = var.single_nat_gateway
  enable_flow_logs   = var.enable_flow_logs
}

module "alb" {
  source = "./modules/alb"

  name              = local.name
  vpc_id            = module.network.vpc_id
  subnet_ids        = module.network.public_subnet_ids
  security_group_id = aws_security_group.alb.id
  target_port       = var.container_port
  certificate_arn   = var.certificate_arn

  # Liveness only. If the load balancer checked the database too, a database
  # blip would mark every task unhealthy at once and turn a partial outage
  # into a total one.
  health_check_path = "/healthz"
}

module "database" {
  source = "./modules/database"

  name                  = local.name
  subnet_ids            = module.network.data_subnet_ids
  security_group_id     = aws_security_group.db.id
  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  multi_az              = var.db_multi_az
  backup_retention_days = var.db_backup_retention_days
  deletion_protection   = var.db_deletion_protection
  skip_final_snapshot   = var.db_skip_final_snapshot
}

module "app" {
  source = "./modules/ecs_service"

  name              = local.name
  region            = var.region
  subnet_ids        = module.network.app_subnet_ids
  security_group_id = aws_security_group.app.id
  target_group_arn  = module.alb.target_group_arn

  image         = var.container_image
  port          = var.container_port
  cpu           = var.task_cpu
  memory        = var.task_memory
  desired_count = var.desired_count
  min_count     = var.min_count
  max_count     = var.max_count

  environment = {
    APP_VERSION = element(split(":", var.container_image), length(split(":", var.container_image)) - 1)
    DB_HOST     = module.database.address
    DB_PORT     = tostring(module.database.port)
    DB_NAME     = module.database.db_name
    DB_USER     = module.database.username
  }

  # "<secret-arn>:password::" pulls just the password key out of the JSON
  # secret that RDS manages.
  secrets = {
    DB_PASSWORD = "${module.database.master_secret_arn}:password::"
  }

  secret_arns = [module.database.master_secret_arn]

  # Tasks cannot start until they can pull the image and reach the database,
  # and they cannot be destroyed cleanly after their network path is gone.
  depends_on = [
    module.network,
    aws_vpc_security_group_egress_rule.app_to_aws_apis,
    aws_vpc_security_group_egress_rule.app_to_db,
    aws_vpc_security_group_ingress_rule.db_from_app,
    aws_vpc_security_group_ingress_rule.app_from_alb,
    aws_vpc_security_group_egress_rule.alb_to_app,
  ]
}
