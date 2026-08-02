# Cloud Lab: OIDC + 自动部署

> 预计时间：90-120 分钟
> 涉及费用：阿里云 RAM 免费，ECS 按量付费（约 ¥0.5/小时）

## 实验目标

在本实验中，你将：
- 理解 OIDC（OpenID Connect）免密钥认证的原理
- 在阿里云 RAM 中配置 OIDC 身份提供商
- 创建 RAM 角色并配置信任策略
- 编写 GitHub Actions Workflow，通过 OIDC 获取临时凭证
- 实现从 GitHub Actions 自动部署应用到 ECS

**核心优势**：无需在 GitHub Secrets 中存储 AccessKey，临时凭证自动过期，安全性大幅提升。

---

## 前置条件

1. 阿里云账号（已实名认证）
2. 一台 ECS 实例（Ubuntu 22.04，用于部署目标）
3. 一个 GitHub 仓库
4. 本地安装 `aliyun` CLI（可选，也可通过控制台操作）
5. 完成 [Lab 01](../labs/01-ci-pipeline.md) 了解 GitHub Actions 基础

---

## 步骤 1: 理解 OIDC 认证流程

```
┌──────────────┐     ①请求 OIDC Token     ┌──────────────┐
│   GitHub     │ ──────────────────────────→│   GitHub     │
│   Actions    │     ②返回 JWT Token       │   OIDC       │
│   Workflow   │ ←──────────────────────────│   Provider   │
└──────┬───────┘                            └──────────────┘
       │
       │ ③ 携带 JWT Token
       ▼
┌──────────────┐     ④验证 Token           ┌──────────────┐
│   Alibaba    │ ──────────────────────────→│   STS        │
│   Cloud RAM  │     ⑤返回临时 AK/SK       │   Service    │
│              │ ←──────────────────────────│              │
└──────────────┘                            └──────────────┘
       │
       │ ⑥ 使用临时凭证
       ▼
┌──────────────┐
│   ECS 部署   │
└──────────────┘
```

关键点：
- GitHub 是 **OIDC Provider**（身份提供者）
- 阿里云是 **Relying Party**（依赖方）
- 临时凭证有效期 1 小时，无需长期存储 AccessKey

---

## 步骤 2: 在阿里云配置 OIDC 身份提供商

### 2.1 创建 OIDC 身份提供商

登录阿里云控制台，进入 **RAM → 身份提供商（IdP）**：

```bash
# 方法一：使用 aliyun CLI
aliyun ram CreateOIDCProvider \
  --OIDCProviderName github-actions \
  --Url https://token.actions.githubusercontent.com \
  --ClientIds '["sts.aliyuncs.com"]' \
  --Description "GitHub Actions OIDC Provider"
```

```
# 方法二：控制台操作
1. 登录阿里云控制台
2. 进入 RAM 控制台 → 身份提供商
3. 点击 "创建身份提供商"
4. 类型选择 "OIDC"
5. 名称：github-actions
6. IdP URL：https://token.actions.githubusercontent.com
7. Client ID：sts.aliyuncs.com
8. 确认创建
```

### 2.2 验证身份提供商创建成功

```bash
aliyun ram GetOIDCProvider --OIDCProviderName github-actions
```

记录输出中的 `Arn`，格式类似：
```
acs:ram::<your-account-id>:oidc-provider/github-actions
```

---

## 步骤 3: 创建 RAM 角色

### 3.1 创建部署角色

```bash
# 创建角色（先创建一个空的信任策略，后面再修改）
aliyun ram CreateRole \
  --RoleName github-actions-deploy \
  --Description "GitHub Actions 部署角色 - OIDC 认证" \
  --MaxSessionDuration 3600
```

### 3.2 配置信任策略

创建文件 `trust-policy.json`：

```json
{
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "sts:AssumeRoleWithOIDC",
      "Principal": {
        "Federated": [
          "acs:ram::<YOUR-ACCOUNT-ID>:oidc-provider/github-actions"
        ]
      },
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:sub": [
            "repo:<YOUR-ORG>/<YOUR-REPO>:ref:refs/heads/main",
            "repo:<YOUR-ORG>/<YOUR-REPO>:environment:production"
          ]
        }
      }
    }
  ],
  "Version": "1"
}
```

> **重要**：将 `<YOUR-ACCOUNT-ID>`、`<YOUR-ORG>`、`<YOUR-REPO>` 替换为实际值。

应用信任策略：

```bash
aliyun ram UpdateRole \
  --RoleName github-actions-deploy \
  --NewAssumeRolePolicyDocument "$(cat trust-policy.json)"
```

### 3.3 理解信任策略中的 Condition

| 字段 | 含义 |
|---|---|
| `token.actions.githubusercontent.com:sub` | JWT Token 中的 `sub` claim，标识调用来源 |
| `repo:org/repo:ref:refs/heads/main` | 仅允许 main 分支的 workflow 使用该角色 |
| `repo:org/repo:environment:production` | 仅允许标记了 `production` environment 的 job |

这种限制确保：
- 其他仓库无法使用该角色
- 非 main 分支的 push 无法部署
- 只有显式标记环境的 job 才能获取凭证

---

## 步骤 4: 为角色授权

为角色附加最小必要权限：

```bash
# 创建自定义策略（仅允许 ECS 相关操作）
cat > deploy-policy.json << 'EOF'
{
  "Version": "1",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ecs:DescribeInstances",
        "ecs:DescribeInstanceStatus",
        "ecs:InvokeCommand",
        "ecs:DescribeInvocationResults"
      ],
      "Resource": "*"
    }
  ]
}
EOF

# 创建策略
aliyun ram CreatePolicy \
  --PolicyName GitHubActionsDeployPolicy \
  --PolicyDocument "$(cat deploy-policy.json)" \
  --Description "GitHub Actions 部署最小权限"

# 绑定到角色
aliyun ram AttachPolicyToRole \
  --PolicyType Custom \
  --PolicyName GitHubActionsDeployPolicy \
  --RoleName github-actions-deploy
```

> **生产环境建议**：将 `Resource` 限制为具体的 ECS 实例 ID，避免使用 `*`。

---

## 步骤 5: 在 GitHub 仓库中配置

### 5.1 记录必要信息

```bash
# 获取你的阿里云账号 ID
aliyun configure get
# 或者在控制台右上角头像处查看

# 获取角色 ARN
aliyun ram GetRole --RoleName github-actions-deploy
# 记录 Arn 字段，格式：acs:ram::1234567890:role/github-actions-deploy
```

### 5.2 添加 GitHub Secrets

在仓库 **Settings → Secrets and variables → Actions** 中添加：

| Secret 名称 | 值 |
|---|---|
| `ALI_ACCOUNT_ID` | 阿里云账号 ID（纯数字） |
| `ECS_INSTANCE_ID` | 目标 ECS 实例 ID |
| `ECS_REGION` | ECS 所在地域，如 `cn-hangzhou` |

> 注意：不需要添加 AccessKey/SecretKey！这就是 OIDC 的优势。

---

## 步骤 6: 编写部署 Workflow

创建 `.github/workflows/deploy.yaml`：

```yaml
name: OIDC Deploy to ECS

on:
  push:
    branches: [main]
  workflow_dispatch:                    # 支持手动触发

jobs:
  deploy:
    runs-on: ubuntu-latest
    environment:
      name: production
      url: http://${{ secrets.ECS_HOST }}:8080

    # 关键：OIDC 需要这两个权限
    permissions:
      id-token: write                 # 获取 OIDC Token
      contents: read                  # 检出代码

    steps:
      - uses: actions/checkout@v4

      # 使用 OIDC 获取临时凭证
      - name: Configure Alibaba Cloud credentials
        uses: aliyun/configure-aliyun@v1
        with:
          role-to-assume: acs:ram::${{ secrets.ALI_ACCOUNT_ID }}:role/github-actions-deploy
          region: ${{ secrets.ECS_REGION }}

      # 验证凭证有效
      - name: Verify credentials
        run: |
          # 查看当前身份
          aliyun sts GetCallerIdentity

          # 查看 ECS 实例状态
          aliyun ecs DescribeInstanceStatus \
            --RegionId ${{ secrets.ECS_REGION }} \
            --InstanceId.1 ${{ secrets.ECS_INSTANCE_ID }}

      # 在 ECS 上执行部署
      - name: Deploy application
        run: |
          REGION=${{ secrets.ECS_REGION }}
          INSTANCE_ID=${{ secrets.ECS_INSTANCE_ID }}

          # 通过云助手（Cloud Assistant）在 ECS 上执行命令
          INVOKE_ID=$(aliyun ecs InvokeCommand \
            --RegionId "$REGION" \
            --InstanceId.1 "$INSTANCE_ID" \
            --CommandContent "$(echo '
              set -e
              echo "=== 开始部署 ==="
              echo "时间: $(date)"

              # 拉取最新镜像
              cd /opt/app
              docker compose pull

              # 滚动重启
              docker compose up -d --remove-orphans

              # 等待服务就绪
              sleep 10

              # 健康检查
              if curl -sf http://localhost:8080/health; then
                echo "=== 部署成功 ==="
              else
                echo "=== 健康检查失败，回滚 ==="
                docker compose down
                exit 1
              fi
            ' | base64)" \
            --Type RunShellScript \
            --output cols=InvokeId rows=InvokeId)

          echo "Command invoked: $INVOKE_ID"

      # 等待并检查执行结果
      - name: Check deployment result
        run: |
          REGION=${{ secrets.ECS_REGION }}
          # 等待命令执行完成
          sleep 30

          aliyun ecs DescribeInvocationResults \
            --RegionId "$REGION" \
            --InvokeId "$INVOKE_ID"
```

---

## 步骤 7: 准备 ECS 部署目标

在目标 ECS 上安装 Docker 和部署脚本：

```bash
# SSH 登录 ECS
ssh root@<ecs-ip>

# 安装 Docker
curl -fsSL https://get.docker.com | sh
sudo systemctl enable --now docker

# 安装 Docker Compose
sudo apt-get install -y docker-compose-plugin

# 创建部署目录
sudo mkdir -p /opt/app
cd /opt/app

# 创建 docker-compose.yaml
cat > docker-compose.yaml << 'EOF'
version: '3.8'
services:
  app:
    image: registry.cn-hangzhou.aliyuncs.com/your-namespace/your-app:latest
    ports:
      - "8080:8080"
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8080/health"]
      interval: 30s
      timeout: 5s
      retries: 3
EOF
```

确保 ECS 上安装了**云助手**（Cloud Assistant），阿里云 ECS 默认已预装。

---

## 步骤 8: 测试完整流程

```bash
# 推送代码到 main 分支
git add .
git commit -m "Add OIDC deploy workflow"
git push origin main
```

在 GitHub Actions 中观察：
1. `Configure credentials` 步骤成功获取临时凭证
2. `Verify credentials` 步骤显示正确的身份
3. `Deploy application` 步骤在 ECS 上执行部署命令
4. `Check deployment result` 步骤确认部署成功

---

## 验证方法

```bash
# 1. 确认临时凭证已使用（在阿里云控制台查看）
# RAM → 操作审计 → 查看 AssumeRoleWithOIDC 事件

# 2. 确认 ECS 上应用已更新
ssh root@<ecs-ip> "docker ps && curl -s http://localhost:8080/health"

# 3. 确认没有长期凭证泄露风险
# GitHub Secrets 中不应该有 ALICLOUD_ACCESS_KEY 或 ALICLOUD_SECRET_KEY
```

---

## 思考题

1. **OIDC 安全**：如果攻击者 fork 了你的仓库并推送代码，他能使用 OIDC 角色吗？为什么？

2. **Condition 限制**：信任策略中的 `sub` condition 起到什么作用？如果去掉 `environment:production` 限制会有什么风险？

3. **临时凭证**：STS 临时凭证默认有效期多长？`MaxSessionDuration` 可以设置多大？

4. **权限最小化**：当前的 `deploy-policy.json` 还有哪些可以收紧的地方？如何限制只能操作特定的 ECS 实例？

5. **故障恢复**：如果部署过程中健康检查失败，当前流程会怎么处理？如何添加自动回滚逻辑？

---

## 清理步骤

```bash
# 1. 删除 RAM 角色绑定
aliyun ram DetachPolicyFromRole \
  --PolicyType Custom \
  --PolicyName GitHubActionsDeployPolicy \
  --RoleName github-actions-deploy

# 2. 删除自定义策略
aliyun ram DeletePolicy --PolicyName GitHubActionsDeployPolicy

# 3. 删除 RAM 角色
aliyun ram DeleteRole --RoleName github-actions-deploy

# 4. 删除 OIDC 身份提供商
aliyun ram DeleteOIDCProvider --OIDCProviderName github-actions

# 5. 删除 GitHub Secrets（在仓库 Settings 中操作）

# 6. 如果 ECS 仅为测试创建，释放 ECS 实例
# aliyun ecs DeleteInstance --InstanceId <id>
```
