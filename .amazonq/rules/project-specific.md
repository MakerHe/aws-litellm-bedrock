# LiteLLM Gateway 项目规则

## 部署配置
- 支持 ECS 和 EKS 两种部署平台
- 使用环境变量配置部署参数（.env 文件）
- 支持已存在 VPC 和新建 VPC 两种模式
- 支持三层子网架构：web（ALB）、app（EKS节点）、db（RDS/Redis）

## 子网配置
- WEB_SUBNET_IDS: ALB 使用的子网（可以是公网或私网）
- APP_SUBNET_IDS: EKS 节点使用的私有子网
- DB_SUBNET_IDS: RDS 和 Redis 使用的数据库子网

## Serverless 优先
- RDS 使用 Aurora Serverless v2（最小 0.5 ACU）
- Redis 使用 ElastiCache Serverless
- 配置合理的扩缩容参数

## 访问控制
- 支持 Internal ALB + 公网域名证书
- 支持 CloudFront + WAF 全球分发
- 支持 Route53 自定义域名
- 集成 Okta OAuth 2.0 JWT 认证

## LiteLLM 特性
- 统一接口访问多个 LLM 提供商
- 支持 AWS Bedrock、SageMaker、OpenAI 等
- 提供预算和速率限制
- 支持 Bedrock Guardrails 和 Managed Prompts
- 提供管理 UI 和 API

## 成本优化
- 使用 Graviton 实例降低成本
- 配置自动扩缩容
- 使用 Serverless 数据库
- 启用 Prompt Caching
