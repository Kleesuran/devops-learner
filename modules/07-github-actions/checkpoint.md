# Module 07: GitHub Actions CI/CD - 自测清单

## Workflow 基础

- [ ] 编写一个包含 push 和 PR 触发器的 Workflow
- [ ] 解释 Workflow、Job、Step、Action 的关系
- [ ] 使用 `actions/checkout`、`actions/setup-python`、`actions/cache`
- [ ] 配置定时触发和手动触发

## Matrix 策略

- [ ] 配置多版本并行测试（Python 3.10/3.11/3.12）
- [ ] 使用 exclude 排除不需要的组合
- [ ] 解释 fail-fast 的作用

## Secrets 管理

- [ ] 配置 Repository Secrets
- [ ] 配置 Environment Secrets 并设置保护规则
- [ ] 解释为什么不应该在 Workflow 中 echo Secrets

## OIDC

- [ ] 解释 OIDC 免密钥认证的原理
- [ ] 在阿里云 RAM 中配置 OIDC 身份提供商
- [ ] 在 Workflow 中使用 `id-token: write` 权限获取临时凭证

## CI/CD 流水线

- [ ] 编写完整的 CI 流水线（测试 → 构建 → 推送镜像）
- [ ] 使用 Docker Buildx 和缓存优化构建速度
- [ ] 配置 CD 流水线自动部署到 ECS
- [ ] 使用 Environment 控制部署审批

## Self-hosted Runner

- [ ] 在 ECS 上安装和配置 Self-hosted Runner
- [ ] 解释 Self-hosted Runner 相比 GitHub-hosted 的优劣

## 实操题

1. 编写一个 Workflow：PR 时运行测试，合并到 main 时构建镜像推送 ACR
2. 配置 OIDC 实现 GitHub Actions 免密钥访问阿里云
3. 在 ECS 上配置 Self-hosted Runner 运行部署任务
