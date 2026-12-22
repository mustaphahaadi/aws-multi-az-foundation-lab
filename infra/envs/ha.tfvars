# No single-AZ dependency anywhere: three AZs, a NAT gateway in each, and a
# synchronous database standby. About twice the cost of dev.

environment        = "ha"
az_count           = 3
single_nat_gateway = false

desired_count = 3
min_count     = 3
max_count     = 9

db_multi_az = true

# Left off so `make down ENV=ha` still works in a lab account. For anything
# real, set db_deletion_protection = true and db_skip_final_snapshot = false.
db_deletion_protection = false
db_skip_final_snapshot = true
