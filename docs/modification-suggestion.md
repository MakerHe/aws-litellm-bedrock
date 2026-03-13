分析代码，针对如下需求提出修改建议。
1. 部署所有的workload 到已经存在的VPC 和 subnet。subnet是从其他AWS Account 共享的。并且采用输入参数的方式接收 web app db 三组subnet
2. LiteLLM 部署在EKS 
3. RDS 和Redis 采用 serverless
4. 使用internal ALB + 公网域名证书

---

我将分析代码并针对您的需求提出修改建议。

---

根据您的需求，我将提供详细的修改建议：

## 修改建议总结

### 1. 使用已存在的VPC和共享Subnet（三组subnet：web/app/db）

**需要修改的文件：**

#### `.env.template` 和 `.env` 文件
添加新的环境变量来接收三组subnet：

```bash
# 已存在的VPC和共享的Subnet配置
EXISTING_VPC_ID="vpc-xxxxx"
WEB_SUBNET_IDS="subnet-xxx,subnet-yyy"  # ALB使用的公网subnet
APP_SUBNET_IDS="subnet-aaa,subnet-bbb"  # EKS节点使用的私有subnet
DB_SUBNET_IDS="subnet-ddd,subnet-eee"   # RDS和Redis使用的数据库subnet
```

#### `litellm-terraform-stack/variables.tf`
添加新变量：

```hcl
variable "web_subnet_ids" {
  description = "Comma-separated list of subnet IDs for web tier (ALB)"
  type        = list(string)
  default     = []
}

variable "app_subnet_ids" {
  description = "Comma-separated list of subnet IDs for app tier (EKS nodes)"
  type        = list(string)
  default     = []
}

variable "db_subnet_ids" {
  description = "Comma-separated list of subnet IDs for database tier (RDS/Redis)"
  type        = list(string)
  default     = []
}
```

#### `litellm-terraform-stack/modules/base/variables.tf`
添加相同的变量定义。

#### `litellm-terraform-stack/modules/base/network.tf`
修改逻辑，当提供subnet IDs时跳过subnet创建：

```hcl
locals {
  creating_new_vpc = var.vpc_id == ""
  use_provided_subnets = length(var.web_subnet_ids) > 0 && length(var.app_subnet_ids) > 0 && length(var.db_subnet_ids) > 0
  
  # 使用提供的subnet或创建的subnet
  final_web_subnet_ids = local.use_provided_subnets ? var.web_subnet_ids : aws_subnet.public[*].id
  final_app_subnet_ids = local.use_provided_subnets ? var.app_subnet_ids : aws_subnet.private[*].id
  final_db_subnet_ids = local.use_provided_subnets ? var.db_subnet_ids : aws_subnet.private[*].id
}
```

#### `litellm-terraform-stack/modules/base/rds.tf`
修改subnet group使用db_subnet_ids：

```hcl
resource "aws_db_subnet_group" "main" {
  name       = "${var.name}-db-subnet-group"
  subnet_ids = local.final_db_subnet_ids
}
```

#### `litellm-terraform-stack/modules/base/redis.tf`
修改subnet group使用db_subnet_ids：

```hcl
resource "aws_elasticache_subnet_group" "redis_subnet_group" {
  name        = "litellm-redis-subnet-group"
  description = "Subnet group for Redis cluster"
  subnet_ids  = local.final_db_subnet_ids
}
```

#### `deploy.sh`
添加环境变量导出：

```bash
export TF_VAR_web_subnet_ids=$(echo $WEB_SUBNET_IDS | tr ',' '\n' | jq -R . | jq -s .)
export TF_VAR_app_subnet_ids=$(echo $APP_SUBNET_IDS | tr ',' '\n' | jq -R . | jq -s .)
export TF_VAR_db_subnet_ids=$(echo $DB_SUBNET_IDS | tr ',' '\n' | jq -R . | jq -s .)
```

### 2. RDS和Redis采用Serverless

#### `litellm-terraform-stack/modules/base/rds.tf`
替换为Aurora Serverless v2：

```hcl
resource "aws_rds_cluster" "database" {
  cluster_identifier      = "${var.name}-litellm-cluster"
  engine                  = "aurora-postgresql"
  engine_mode             = "provisioned"
  engine_version          = "15.5"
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
}

resource "aws_rds_cluster_instance" "database" {
  identifier              = "${var.name}-litellm-instance"
  cluster_identifier      = aws_rds_cluster.database.id
  instance_class          = "db.serverless"
  engine                  = aws_rds_cluster.database.engine
  engine_version          = aws_rds_cluster.database.engine_version
  performance_insights_enabled = true
  monitoring_interval     = 60
  monitoring_role_arn     = aws_iam_role.rds_enhanced_monitoring.arn
}
```

#### `litellm-terraform-stack/modules/base/redis.tf`
替换为ElastiCache Serverless：

```hcl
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
  subnet_ids               = local.final_db_subnet_ids
}
```

#### 更新outputs和变量引用
需要修改`modules/base/outputs.tf`中的Redis相关输出，因为serverless的endpoint格式不同。

### 3. 使用Internal ALB + 公网域名证书

#### `.env.template`
修改配置：

```bash
PUBLIC_LOAD_BALANCER="false"  # 改为false使用internal ALB
USE_ROUTE53="true"
CERTIFICATE_ARN="arn:aws:acm:region:account:certificate/xxx"  # 公网域名证书
HOSTED_ZONE_NAME="example.com"
RECORD_NAME="genai"
```

#### `litellm-terraform-stack/modules/eks/main.tf`
Ingress配置已经支持internal ALB，只需确保：

```hcl
"alb.ingress.kubernetes.io/scheme" = var.public_load_balancer ? "internet-facing" : "internal"
```

这个配置已经存在，当`PUBLIC_LOAD_BALANCER="false"`时会自动创建internal ALB。

### 4. 确保EKS部署

#### `.env`
确保设置：

```bash
DEPLOYMENT_PLATFORM="EKS"
```

## 关键注意事项

1. **跨账户共享Subnet**：确保当前账户有权限在共享的subnet中创建资源（ENI、ALB等）
2. **Security Groups**：需要确保RDS和Redis的安全组允许来自app subnet的流量
3. **Route53**：internal ALB配合公网域名需要确保DNS解析正确配置
4. **Aurora Serverless v2**：需要至少一个实例，不能完全缩容到0
5. **ElastiCache Serverless**：目前仅在部分区域可用，需要检查区域支持

## 成本优化

- Aurora Serverless v2 最小0.5 ACU（约$43/月）
- ElastiCache Serverless 按实际使用的ECPU和存储计费
- Internal ALB 价格与public ALB相同

这些修改将使您的部署更加灵活，支持共享VPC架构，并通过serverless降低成本。