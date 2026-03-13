# Terraform 最佳实践规则

## 代码风格
- 使用 2 空格缩进
- 变量名使用 snake_case
- 资源名使用有意义的描述性名称
- 使用 locals 简化重复表达式

## 模块化
- 将相关资源组织到模块中
- 使用 variables.tf、outputs.tf、main.tf 标准文件结构
- 模块应该是可重用和可配置的

## 安全性
- 敏感数据使用 AWS Secrets Manager 或 SSM Parameter Store
- 启用资源加密（RDS、S3、EBS）
- 使用最小权限原则配置 IAM 角色和策略
- 安全组规则应该明确且最小化

## 状态管理
- 使用 S3 后端存储 Terraform 状态
- 启用状态文件加密和版本控制
- 使用 DynamoDB 进行状态锁定

## 资源命名
- 使用 ${var.name} 前缀统一命名
- 添加环境标识符（dev/staging/prod）
- 使用标签（tags）标记所有支持的资源
