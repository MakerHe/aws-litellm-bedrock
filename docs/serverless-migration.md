# Serverless 迁移指南

## 概述

本次迁移将 RDS PostgreSQL 和 ElastiCache Redis 升级为 Serverless 版本：
- **RDS** → **Aurora Serverless v2**
- **ElastiCache Redis** → **ElastiCache Serverless**

## 主要变更

### 1. Aurora Serverless v2

**变更内容：**
- 从 `aws_db_instance` 迁移到 `aws_rds_cluster` + `aws_rds_cluster_instance`
- 使用 `db.serverless` 实例类型
- 配置自动扩缩容：最小 0.5 ACU，最大 2 ACU

**优势：**
- 按实际使用的计算容量付费
- 自动扩缩容，无需手动调整实例大小
- 保持高可用性（Aurora 集群架构）
- 最小 0.5 ACU 约 $43/月起

**配置参数：**
```hcl
serverlessv2_scaling_configuration {
  min_capacity = 0.5  # 最小 ACU
  max_capacity = 2    # 最大 ACU
}
```

### 2. ElastiCache Serverless

**变更内容：**
- 从 `aws_elasticache_replication_group` 迁移到 `aws_elasticache_serverless_cache`
- 移除 subnet group 和 parameter group（Serverless 自动管理）
- 配置数据存储和 ECPU 限制

**优势：**
- 按实际使用的 ECPU 和存储付费
- 自动扩缩容和高可用性
- 简化配置管理
- 无需管理节点类型和数量

**配置参数：**
```hcl
cache_usage_limits {
  data_storage {
    maximum = 10    # 最大 10 GB
    unit    = "GB"
  }
  ecpu_per_second {
    maximum = 5000  # 最大 5000 ECPU/秒
  }
}
```

## 文件变更清单

### 修改的文件

1. **litellm-terraform-stack/modules/base/rds.tf**
   - 替换 `aws_db_instance` 为 `aws_rds_cluster` + `aws_rds_cluster_instance`
   - 更新 parameter group 为 `aws_rds_cluster_parameter_group`
   - 配置 serverless v2 扩缩容参数

2. **litellm-terraform-stack/modules/base/redis.tf**
   - 替换 `aws_elasticache_replication_group` 为 `aws_elasticache_serverless_cache`
   - 移除 subnet group 和 parameter group 资源
   - 配置 cache usage limits

3. **litellm-terraform-stack/modules/base/outputs.tf**
   - 更新 RDS endpoint 引用：`aws_db_instance.database.endpoint` → `aws_rds_cluster.database.endpoint`
   - 更新 Redis endpoint 引用：`aws_elasticache_replication_group.redis.primary_endpoint_address` → `aws_elasticache_serverless_cache.redis.endpoint[0].address`

## 部署步骤

### 0. 查找可用的 Aurora PostgreSQL 版本（可选）

```bash
# 查询您所在区域支持的 Aurora PostgreSQL 版本
aws rds describe-db-engine-versions \
  --engine aurora-postgresql \
  --region <your-region> \
  --query "DBEngineVersions[?contains(SupportedEngineModes, 'provisioned')].{Version:EngineVersion,ServerlessV2:contains(SupportedFeatureNames, 'Serverlessv2')}" \
  --output table

# 如果需要指定版本，在 rds.tf 中取消注释并设置 engine_version
# 常见版本：15.4, 14.9, 13.12
```

**注意**：当前配置不指定 `engine_version`，将使用 AWS 默认的最新稳定版本。如果需要特定版本，请在 `rds.tf` 中添加 `engine_version = "15.4"` 参数。

### 1. 备份现有数据（重要！）

```bash
# 备份 RDS 数据库
aws rds create-db-snapshot \
  --db-instance-identifier litellm-stack-litellm-db \
  --db-snapshot-identifier litellm-backup-$(date +%Y%m%d)

# 备份 Redis 数据（如果需要）
aws elasticache create-snapshot \
  --replication-group-id litellm-stack-redis \
  --snapshot-name litellm-redis-backup-$(date +%Y%m%d)
```

### 2. 销毁现有资源

```bash
cd litellm-terraform-stack
terraform destroy -target=module.base.aws_db_instance.database
terraform destroy -target=module.base.aws_elasticache_replication_group.redis
```

### 3. 应用新配置

```bash
terraform plan
terraform apply
```

### 4. 验证部署

```bash
# 检查 Aurora Serverless v2 集群
aws rds describe-db-clusters --db-cluster-identifier litellm-stack-litellm-cluster

# 检查 ElastiCache Serverless
aws elasticache describe-serverless-caches --serverless-cache-name litellm-stack-redis-serverless
```

### 5. 恢复数据（如果需要）

```bash
# 从快照恢复到 Aurora Serverless v2
# 注意：需要先创建临时 RDS 实例，然后迁移数据到 Aurora
```

## 成本对比

### RDS → Aurora Serverless v2

| 配置 | 传统 RDS | Aurora Serverless v2 |
|------|----------|---------------------|
| 实例类型 | db.t3.micro (Multi-AZ) | 0.5-2 ACU |
| 月成本 | ~$98 | ~$43-172 |
| 扩缩容 | 手动 | 自动 |

### ElastiCache → ElastiCache Serverless

| 配置 | 传统 Redis | ElastiCache Serverless |
|------|-----------|----------------------|
| 节点类型 | cache.t3.micro x2 | 按需 ECPU |
| 月成本 | ~$25 | 按实际使用 |
| 扩缩容 | 手动 | 自动 |

## 注意事项

### Aurora Serverless v2

1. **最小容量**：不能完全缩容到 0，最小 0.5 ACU
2. **区域支持**：确认目标区域支持 Aurora Serverless v2
3. **引擎版本**：使用 PostgreSQL 15.5（Aurora 兼容版本）
4. **连接字符串**：使用集群 endpoint 而非实例 endpoint

### ElastiCache Serverless

1. **区域支持**：仅在部分区域可用（us-east-1, us-west-2 等）
2. **引擎版本**：使用 Redis 7.x
3. **Endpoint 格式**：使用 `endpoint[0].address` 获取连接地址
4. **认证**：Serverless 不支持 auth token，需要依赖安全组和 VPC 隔离

## 回滚计划

如果迁移出现问题，可以回滚到原配置：

```bash
# 1. 恢复原 Terraform 配置文件
git checkout HEAD~1 -- litellm-terraform-stack/modules/base/rds.tf
git checkout HEAD~1 -- litellm-terraform-stack/modules/base/redis.tf
git checkout HEAD~1 -- litellm-terraform-stack/modules/base/outputs.tf

# 2. 销毁 Serverless 资源
terraform destroy -target=module.base.aws_rds_cluster.database
terraform destroy -target=module.base.aws_elasticache_serverless_cache.redis

# 3. 重新部署传统资源
terraform apply
```

## 监控和优化

### Aurora Serverless v2

```bash
# 监控 ACU 使用情况
aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name ServerlessDatabaseCapacity \
  --dimensions Name=DBClusterIdentifier,Value=litellm-stack-litellm-cluster \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average
```

### ElastiCache Serverless

```bash
# 监控 ECPU 使用情况
aws cloudwatch get-metric-statistics \
  --namespace AWS/ElastiCache \
  --metric-name ElastiCacheProcessingUnits \
  --dimensions Name=ServerlessCacheName,Value=litellm-stack-redis-serverless \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average
```

## 常见问题

### Q: Aurora Serverless v2 能否缩容到 0？
A: 不能。最小容量为 0.5 ACU，这是为了保持集群可用性。

### Q: ElastiCache Serverless 支持所有 Redis 命令吗？
A: 支持大部分 Redis 7.x 命令，但某些管理命令可能受限。

### Q: 如何调整扩缩容参数？
A: 修改 Terraform 配置中的 `min_capacity`、`max_capacity` 和 `cache_usage_limits`，然后执行 `terraform apply`。

### Q: Serverless 版本的性能如何？
A: 性能取决于配置的容量上限。Aurora Serverless v2 和 ElastiCache Serverless 都能提供与传统版本相当的性能。

## 参考文档

- [Aurora Serverless v2 文档](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-serverless-v2.html)
- [ElastiCache Serverless 文档](https://docs.aws.amazon.com/AmazonElastiCache/latest/red-ug/serverless.html)
- [Aurora Serverless v2 定价](https://aws.amazon.com/rds/aurora/pricing/)
- [ElastiCache Serverless 定价](https://aws.amazon.com/elasticache/pricing/)
