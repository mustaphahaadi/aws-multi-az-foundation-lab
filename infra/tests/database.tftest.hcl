mock_provider "aws" {
  source = "./tests/mocks"
}

variables {
  name                  = "test"
  subnet_ids            = ["subnet-aaaa", "subnet-bbbb"]
  security_group_id     = "sg-db"
  instance_class        = "db.t4g.micro"
  allocated_storage     = 20
  multi_az              = false
  backup_retention_days = 7
  deletion_protection   = false
  skip_final_snapshot   = true
}

run "database_is_private_and_encrypted" {
  module {
    source = "./modules/database"
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted
    error_message = "Storage encryption must be on. It cannot be enabled later without a snapshot and restore."
  }

  assert {
    condition     = aws_db_instance.this.publicly_accessible == false
    error_message = "The database must not be publicly accessible."
  }

  assert {
    condition     = aws_db_instance.this.manage_master_user_password
    error_message = "Let RDS manage the master password in Secrets Manager so it never reaches tfvars or state."
  }

  assert {
    condition     = one([for p in aws_db_parameter_group.this.parameter : p.value if p.name == "rds.force_ssl"]) == "1"
    error_message = "rds.force_ssl must be 1 so the database rejects unencrypted connections."
  }
}

run "backups_are_kept" {
  module {
    source = "./modules/database"
  }

  assert {
    condition     = aws_db_instance.this.backup_retention_period == 7
    error_message = "backup_retention_period must follow var.backup_retention_days. Zero disables backups."
  }
}

run "multi_az_follows_the_variable" {
  module {
    source = "./modules/database"
  }

  variables {
    multi_az = true
  }

  assert {
    condition     = aws_db_instance.this.multi_az
    error_message = "multi_az must follow var.multi_az, otherwise the ha environment silently runs a single-AZ database."
  }
}
