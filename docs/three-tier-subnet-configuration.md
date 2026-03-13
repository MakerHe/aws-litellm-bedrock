# 三层子网架构配置指南

## 概述

本项目支持三层子网架构，适用于已存在的 VPC 和跨账户共享子网场景：

- **WEB 层**: ALB 使用的子网（可以是公网或私网）
- **APP 层**: EKS/ECS 节点使用的私有子网
- **DB 层**: RDS 和 Redis 使用的数据库子网

## 配置方式

### 1. 环境变量配置

在 `.env` 文件中配置三组子网 ID（逗号分隔，不要有空格）：

```bash
# VPC 配置
EXISTING_VPC_ID="vpc-xxxxx"

# 三层子网配置（逗号分隔，不要有空格）
WEB_SUBNET_IDS="subnet-web1,subnet-web2"      # ALB 子网
APP_SUBNET_IDS="subnet-app1,subnet-app2"      # EKS/ECS 节点子网
DB_SUBNET_IDS="subnet-db1,subnet-db2"         # RDS/Redis 子网
```

**注意**: 
- 子网 ID 之间用逗号分隔
- 不要在逗号前后添加空格
- 部署脚本会自动将其转换为 Terraform 需要的 JSON 数组格式

### 2. 子网要求

#### WEB 层子网
- 至少 2 个子网，分布在不同可用区
- 如果 `PUBLIC_LOAD_BALANCER=true`，需要是公有子网（有 IGW 路由）
- 如果 `PUBLIC_LOAD_BALANCER=false`，可以是私有子网

#### APP 层子网
- 至少 2 个子网，分布在不同可用区
- 必须是私有子网
- 需要有 NAT Gateway 或 VPC Endpoints 访问 AWS 服务

#### DB 层子网
- 至少 2 个子网，分布在不同可用区
- 必须是私有子网
- 建议使用独立的数据库子网层

## 使用场景

### 场景 1: 使用已存在的 VPC

```bash
# .env 配置
EXISTING_VPC_ID="vpc-12345678"
WEB_SUBNET_IDS="subnet-web1,subnet-web2"
APP_SUBNET_IDS="subnet-app1,subnet-app2"
DB_SUBNET_IDS="subnet-db1,subnet-db2"
PUBLIC_LOAD_BALANCER="true"
```

### 场景 2: 跨账户共享子网

```bash
# .env 配置
EXISTING_VPC_ID="vpc-shared-12345678"
WEB_SUBNET_IDS="subnet-shared-web1,subnet-shared-web2"
APP_SUBNET_IDS="subnet-shared-app1,subnet-shared-app2"
DB_SUBNET_IDS="subnet-shared-db1,subnet-shared-db2"
```

### 场景 3: Internal ALB + 私有子网

```bash
# .env 配置
EXISTING_VPC_ID="vpc-12345678"
WEB_SUBNET_IDS="subnet-private-web1,subnet-private-web2"  # 私有子网
APP_SUBNET_IDS="subnet-private-app1,subnet-private-app2"
DB_SUBNET_IDS="subnet-private-db1,subnet-private-db2"
PUBLIC_LOAD_BALANCER="false"  # Internal ALB
```

## 新建 VPC 的行为

如果 `EXISTING_VPC_ID` 为空，系统会自动创建新 VPC，此时：

- 自动创建 2 个公有子网（WEB 层）
- 自动创建 2 个私有子网（APP 和 DB 层共用）
- 不需要配置 `WEB_SUBNET_IDS`、`APP_SUBNET_IDS`、`DB_SUBNET_IDS`

## 架构图

```
┌─────────────────────────────────────────────────────────┐
│                         VPC                              │
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  WEB 层 (公有或私有子网)                        │    │
│  │  - ALB                                          │    │
│  │  - subnet-web1, subnet-web2                     │    │
│  └────────────────────────────────────────────────┘    │
│                         │                               │
│  ┌────────────────────────────────────────────────┐    │
│  │  APP 层 (私有子网)                              │    │
│  │  - EKS Nodes / ECS Tasks                        │    │
│  │  - subnet-app1, subnet-app2                     │    │
│  └────────────────────────────────────────────────┘    │
│                         │                               │
│  ┌────────────────────────────────────────────────┐    │
│  │  DB 层 (私有子网)                               │    │
│  │  - RDS (Aurora)                                 │    │
│  │  - ElastiCache (Redis)                          │    │
│  │  - subnet-db1, subnet-db2                       │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
└─────────────────────────────────────────────────────────┘
```

## 安全组规则

系统会自动配置以下安全组规则：

1. **ALB 安全组** → 允许来自互联网或 VPC 的流量
2. **ECS/EKS 安全组** → 允许来自 ALB 的流量
3. **RDS 安全组** → 允许来自 ECS/EKS 的流量
4. **Redis 安全组** → 允许来自 ECS/EKS 的流量

## 验证配置

部署前验证子网配置：

```bash
# 检查子网是否存在
aws ec2 describe-subnets --subnet-ids subnet-web1 subnet-web2

# 检查子网所属 VPC
aws ec2 describe-subnets --subnet-ids subnet-web1 --query 'Subnets[0].VpcId'

# 检查子网可用区分布
aws ec2 describe-subnets --subnet-ids subnet-web1 subnet-web2 \
  --query 'Subnets[*].[SubnetId,AvailabilityZone]'
```

## 故障排查

### 问题 1: Terraform 报错 "Variables not allowed"

**错误**: `Error: Variables not allowed on <value for var.xxx_subnet_ids>`

**原因**: 子网 ID 格式不正确

**解决**: 
- 确保 `.env` 中子网 ID 用逗号分隔，不要有空格
- 正确格式: `WEB_SUBNET_IDS="subnet-1,subnet-2"`
- 错误格式: `WEB_SUBNET_IDS="subnet-1, subnet-2"` (有空格)
- 错误格式: `WEB_SUBNET_IDS="[\"subnet-1\",\"subnet-2\"]"` (不要手动写 JSON)

### 问题 2: 子网不在同一个 VPC

**错误**: `Subnets must be in the same VPC`

**解决**: 确保所有子网都属于 `EXISTING_VPC_ID` 指定的 VPC

### 问题 3: 子网可用区不足

**错误**: `At least 2 subnets in different AZs required`

**解决**: 确保每层至少有 2 个子网，且分布在不同可用区

### 问题 4: APP 层无法访问互联网

**错误**: ECS/EKS 无法拉取镜像或访问 AWS 服务

**解决**: 
- 确保 APP 层子网有 NAT Gateway 路由
- 或配置 `CREATE_VPC_ENDPOINTS_IN_EXISTING_VPC=true`

## 最佳实践

1. **使用独立的数据库子网层**: 将 DB 层与 APP 层分离，提高安全性
2. **跨可用区部署**: 每层至少 2 个子网，分布在不同 AZ
3. **最小权限原则**: 使用安全组严格控制层间访问
4. **使用 VPC Endpoints**: 减少 NAT Gateway 成本，提高安全性
5. **标签管理**: 为子网添加清晰的标签，便于识别和管理

## 相关配置

- [AWS 架构规则](.amazonq/rules/aws-architecture.md)
- [项目特定规则](.amazonq/rules/project-specific.md)
- [VPC 迁移指南](~/.aws/amazonq/prompts/vpc-migration.md)
