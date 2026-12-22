output "alb_url" {
  value = module.alb.url
}

output "availability_zones" {
  value = module.network.azs
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "ecs_cluster" {
  value = module.app.cluster_name
}

output "ecs_service" {
  value = module.app.service_name
}

output "log_group" {
  value = module.app.log_group
}

output "db_identifier" {
  value = module.database.identifier
}
