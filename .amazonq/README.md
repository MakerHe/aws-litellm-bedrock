# Amazon Q 工作区初始化完成

## 已创建的配置

### 1. Rules（规则文件）- 自动加载
位置：`.amazonq/rules/`

- **terraform-best-practices.md**: Terraform 代码风格和最佳实践
- **aws-architecture.md**: AWS 架构设计规则
- **project-specific.md**: LiteLLM Gateway 项目特定规则

这些规则会自动应用到每次 Chat 和 Inline Chat 请求中。

### 2. Prompts（保存的提示词）- 手动引用
位置：`~/.aws/amazonq/prompts/`

使用方式：在聊天中输入 `@prompt-name` 引用

- **@vpc-migration**: VPC 迁移到已存在 VPC 和共享子网
- **@serverless-migration**: 迁移到 Serverless 数据库（Aurora Serverless v2 + ElastiCache Serverless）
- **@internal-alb**: 配置 Internal ALB + 公网域名证书

### 3. MCP 服务器配置
位置：`~/.aws/amazonq/mcp-config.json`

推荐的 MCP 服务器：

#### aws-cli
- 功能：直接执行 AWS CLI 命令
- 用途：查询 AWS 资源、验证配置、获取账户信息

#### terraform
- 功能：Terraform 操作和验证
- 用途：验证配置、格式化代码、查看计划

#### git
- 功能：Git 仓库操作
- 用途：查看提交历史、分支管理、代码变更

#### filesystem
- 功能：文件系统访问
- 用途：读取和修改项目文件

## 使用示例

### 使用 Prompt
```
@vpc-migration 帮我实现 VPC 迁移
```

### 使用 Rules
Rules 会自动应用，无需手动引用。Amazon Q 会自动遵循：
- Terraform 代码风格
- AWS 架构最佳实践
- 项目特定要求

### 使用 MCP
MCP 服务器需要在 IDE 设置中启用，然后 Amazon Q 可以：
- 查询 AWS 资源状态
- 验证 Terraform 配置
- 访问项目文件

## 针对您的需求

根据 `docs/modification-suggestion.md`，您需要：

1. **部署到已存在的 VPC 和共享子网**
   ```
   @vpc-migration 帮我实现三组子网的配置
   ```

2. **迁移到 Serverless 数据库**
   ```
   @serverless-migration 帮我将 RDS 和 Redis 改为 Serverless
   ```

3. **配置 Internal ALB**
   ```
   @internal-alb 帮我配置 Internal ALB 和公网证书
   ```

## 下一步

1. 在 IDE 中启用 MCP 服务器（如果支持）
2. 使用 `@prompt-name` 引用保存的提示词
3. Rules 会自动应用到所有对话中
4. 开始修改代码实现您的需求

## 文件位置总结

```
/home/makerhe/aws-litellm-bedrock/.amazonq/rules/
├── terraform-best-practices.md
├── aws-architecture.md
└── project-specific.md

/home/makerhe/.aws/amazonq/prompts/
├── vpc-migration.md
├── serverless-migration.md
└── internal-alb.md

/home/makerhe/.aws/amazonq/
└── mcp-config.json
```
