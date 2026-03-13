# We replicate the logic:
#  Secret for DB user "llmproxy", random password, exclude punctuation

# Random passwords
resource "random_password" "db_password_main" {
  length  = 16
  special = false
}

resource "aws_secretsmanager_secret" "db_secret_main" {
  name_prefix = "${var.name}-DBSecret-"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "db_secret_main_version" {
  secret_id     = aws_secretsmanager_secret.db_secret_main.id
  secret_string = jsonencode({
    username = "llmproxy"
    password = random_password.db_password_main.result
  })
}

#############################################
# RDS SECURITY GROUP
#############################################

resource "aws_security_group" "db_sg" {
  name        = "${var.name}-db-sg"
  description = "Security group for RDS instance"
  vpc_id      = local.final_vpc_id

  egress {
    description = "allow all outbound access"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

#############################################
# RDS INSTANCES
#############################################

# Subnet group for the DB
resource "aws_db_subnet_group" "main" {
  name       = "${var.name}-db-subnet-group"
  subnet_ids = local.db_subnet_ids
}

resource "aws_rds_cluster_parameter_group" "example_pg" {
  name   = "aurora-postgres-parameter-group"
  family = "aurora-postgresql15"

  parameter {
    name  = "log_statement"
    value = "all"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1"
  }
}

# Aurora Serverless v2 Cluster
resource "aws_rds_cluster" "database" {
  cluster_identifier      = "${var.name}-litellm-cluster"
  engine                  = "aurora-postgresql"
  engine_mode             = "provisioned"
  # Use latest available version in the region
  # Common versions: 15.4, 14.9, 13.12
  database_name           = "litellm"
  master_username         = jsondecode(aws_secretsmanager_secret_version.db_secret_main_version.secret_string)["username"]
  master_password         = jsondecode(aws_secretsmanager_secret_version.db_secret_main_version.secret_string)["password"]
  db_subnet_group_name    = aws_db_subnet_group.main.name
  vpc_security_group_ids  = [aws_security_group.db_sg.id]
  skip_final_snapshot     = true
  deletion_protection     = false
  storage_encrypted       = true
  enabled_cloudwatch_logs_exports = ["postgresql"]
  
  serverlessv2_scaling_configuration {
    min_capacity = 0.5
    max_capacity = 2
  }
  
  apply_immediately = true
}

resource "aws_rds_cluster_instance" "database" {
  identifier              = "${var.name}-litellm-instance"
  cluster_identifier      = aws_rds_cluster.database.id
  instance_class          = "db.serverless"
  engine                  = aws_rds_cluster.database.engine
  # engine_version is inherited from cluster
  performance_insights_enabled = true
  monitoring_interval     = 60
  monitoring_role_arn     = aws_iam_role.rds_enhanced_monitoring.arn
  apply_immediately       = true
}