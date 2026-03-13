#############################################
# REDIS SECURITY GROUP
#############################################

resource "aws_security_group" "redis_sg" {
  name        = "${var.name}-redis-sg"
  description = "Security group for Redis cluster"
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
# ELASTICACHE SERVERLESS
#############################################

# Random passwords
resource "random_password" "redis_password_main" {
  length  = 18
  special = false
}

resource "aws_elasticache_serverless_cache" "redis" {
  engine = "redis"
  name   = "${var.name}-redis-serverless"
  
  cache_usage_limits {
    data_storage {
      maximum = 10
      unit    = "GB"
    }
    ecpu_per_second {
      maximum = 5000
    }
  }
  
  daily_snapshot_time      = "09:00"
  description              = "Redis serverless cache for LiteLLM"
  major_engine_version     = "7"
  snapshot_retention_limit = 1
  security_group_ids       = [aws_security_group.redis_sg.id]
  subnet_ids               = local.db_subnet_ids
}
