# AWS 架构规则

## VPC 和网络
- 使用多可用区部署提高可用性
- 公有子网用于 ALB，私有子网用于应用和数据库
- 使用 NAT Gateway 提供私有子网的出站访问
- 支持使用已存在的 VPC 和跨账户共享的子网

## 计算资源
- EKS 节点使用 Managed Node Groups
- 优先使用 ARM 架构（Graviton）降低成本
- 配置自动扩展策略
- 使用 Fargate 或 Serverless 选项降低运维成本

## 数据库
- 优先使用 Aurora Serverless v2 实现弹性伸缩
- 启用多可用区部署
- 配置自动备份和快照
- 使用 ElastiCache Serverless 替代传统 Redis 集群

## 负载均衡
- 支持 Internal ALB 和 Internet-facing ALB
- 使用 ACM 管理 SSL/TLS 证书
- 配置健康检查和目标组
- 集成 WAF 提供安全防护

## 安全
- 所有数据传输使用 TLS 1.2+
- 启用 CloudWatch 日志和监控
- 使用 KMS 加密敏感数据
- 实施最小权限 IAM 策略
