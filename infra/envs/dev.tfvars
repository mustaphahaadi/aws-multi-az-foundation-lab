# Cheapest shape that is still genuinely multi-AZ at the app and network layers.
# The compromises (one NAT gateway, single-AZ database) are spelled out in the
# README under "Decisions and trade-offs".

environment        = "dev"
az_count           = 2
single_nat_gateway = true

desired_count = 2
min_count     = 2
max_count     = 4

db_multi_az = false
