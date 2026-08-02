# Module 07: GitHub Actions CI/CD

> 预计学习时间：9 天

## 学习目标

完成本模块后，你将能够：
- 编写完整的 GitHub Actions Workflow
- 使用 Matrix 策略并行测试多版本
- 管理 Secrets 和 Environment
- 配置 OIDC 免密钥访问阿里云
- 构建从代码到部署的全自动流水线
- 使用 Reusable Workflows 和 Composite Actions
- 实现蓝绿部署和金丝雀发布
- 优化 Workflow 成本和安全性

---

## 1. Workflow 基础

### 1.1 核心概念

```
Workflow（工作流）
├── Trigger（触发器）— 什么时候运行
├── Job（作业）— 做什么（运行在 Runner 上）
│   ├── Step（步骤）— 具体操作
│   │   ├── Action（动作）— 可复用的步骤单元
│   │   └── Run command（命令）— 直接执行 shell 命令
│   └── Step ...
└── Job ...
```

### 1.2 基本 Workflow

```yaml
# .github/workflows/ci.yaml
name: CI Pipeline

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup Python
        uses: actions/setup-python@v5
        with:
          python-version: '3.12'

      - name: Install dependencies
        run: pip install -r requirements.txt

      - name: Run tests
        run: pytest --junitxml=test-results.xml

      - name: Upload test results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-results
          path: test-results.xml
```

### 1.3 触发器配置

```yaml
on:
  # 代码推送
  push:
    branches: [main]
    paths:
      - 'src/**'
      - '!docs/**'              # 排除 docs 目录

  # Pull Request
  pull_request:
    branches: [main]
    types: [opened, synchronize, reopened]

  # 定时触发
  schedule:
    - cron: '0 2 * * *'         # 每天凌晨 2 点

  # 手动触发
  workflow_dispatch:
    inputs:
      environment:
        description: '部署环境'
        required: true
        default: 'staging'
        type: choice
        options: [staging, production]

  # 其他 workflow 完成后触发
  workflow_run:
    workflows: ["CI"]
    types: [completed]
```

---

## 2. 常用 Actions

```yaml
steps:
  # 检出代码
  - uses: actions/checkout@v4

  # 设置语言环境
  - uses: actions/setup-python@v5
    with:
      python-version: '3.12'

  - uses: actions/setup-node@v4
    with:
      node-version: '20'

  - uses: actions/setup-go@v5
    with:
      go-version: '1.22'

  # 缓存依赖
  - uses: actions/cache@v4
    with:
      path: ~/.cache/pip
      key: ${{ runner.os }}-pip-${{ hashFiles('**/requirements.txt') }}
      restore-keys: |
        ${{ runner.os }}-pip-

  # Docker 构建与推送
  - uses: docker/setup-buildx-action@v3
  - uses: docker/login-action@v3
    with:
      registry: registry.cn-hangzhou.aliyuncs.com
      username: ${{ secrets.ACR_USERNAME }}
      password: ${{ secrets.ACR_PASSWORD }}
  - uses: docker/build-push-action@v5
    with:
      context: .
      push: true
      tags: registry.cn-hangzhou.aliyuncs.com/ns/app:${{ github.sha }}
      cache-from: type=gha
      cache-to: type=gha,mode=max
```

---

## 3. Matrix 策略

```yaml
jobs:
  test:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        python-version: ['3.10', '3.11', '3.12']
        os: [ubuntu-latest, macos-latest]
        exclude:
          - python-version: '3.10'
            os: macos-latest
      fail-fast: false              # 一个失败不取消其他

    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: ${{ matrix.python-version }}
      - run: pip install -r requirements.txt
      - run: pytest
```

---

## 4. Secrets 管理

### 4.1 Repository Secrets

```
Settings → Secrets and variables → Actions → New repository secret

常用 Secrets：
- ALICLOUD_ACCESS_KEY
- ALICLOUD_SECRET_KEY
- DOCKER_PASSWORD
- DEPLOY_SSH_KEY
```

```yaml
steps:
  - name: Deploy
    env:
      ALICLOUD_ACCESS_KEY: ${{ secrets.ALICLOUD_ACCESS_KEY }}
      ALICLOUD_SECRET_KEY: ${{ secrets.ALICLOUD_SECRET_KEY }}
    run: |
      terraform init
      terraform apply -auto-approve
```

### 4.2 Environment Secrets（更安全）

```
Settings → Environments → New environment → 添加 Secrets

优势：
- 可以设置保护规则（需要审批）
- 可以限制哪些分支能使用
```

```yaml
jobs:
  deploy:
    environment: production       # 使用 production 环境
    runs-on: ubuntu-latest
    steps:
      - run: echo "Deploying..."
```

---

## 5. OIDC 免密钥访问阿里云

**传统方式**：将 AccessKey 存在 GitHub Secrets 中（有泄露风险）
**OIDC 方式**：GitHub 作为身份提供者，通过 OIDC 协议获取临时凭证（无需长期密钥）

### 5.1 阿里云配置

```bash
# 1. 创建 RAM OIDC 角色
# 阿里云控制台 → RAM → 身份提供商 → 创建 OIDC 身份提供商
# Provider URL: https://token.actions.githubusercontent.com
# Client ID: sts.aliyuncs.com

# 2. 创建 RAM 角色并关联身份提供商
# RAM → 角色 → 创建角色 → 选择 "IdP" 类型
# 选择刚创建的 OIDC 提供商
# 设置条件：
#   Condition: StringEquals
#   Key: token.actions.githubusercontent.com:sub
#   Value: repo:your-org/your-repo:ref:refs/heads/main
```

### 5.2 Workflow 配置

```yaml
jobs:
  deploy:
    runs-on: ubuntu-latest
    permissions:
      id-token: write           # 必须：允许获取 OIDC token
      contents: read
    steps:
      - uses: actions/checkout@v4

      - name: Configure Alibaba Cloud credentials
        uses: aliyun/configure-aliyun@v1
        with:
          role-to-assume: acs:ram::1234567890:role/github-actions-role
          region: cn-hangzhou

      - name: Deploy with Terraform
        run: |
          terraform init
          terraform apply -auto-approve
```

---

## 6. 完整 CI/CD 流水线

```yaml
# .github/workflows/pipeline.yaml
name: Full CI/CD Pipeline

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

env:
  ACR_REGISTRY: registry.cn-hangzhou.aliyuncs.com
  ACR_NAMESPACE: my-namespace
  IMAGE_NAME: myapp

jobs:
  # ============ CI: 测试与构建 ============
  test:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:16-alpine
        env:
          POSTGRES_USER: test
          POSTGRES_PASSWORD: test
          POSTGRES_DB: testdb
        ports: ['5432:5432']
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5

    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-python@v5
        with:
          python-version: '3.12'
          cache: 'pip'

      - run: pip install -r requirements.txt
      - run: pip install pytest pytest-cov
      - run: pytest --cov=app --junitxml=test-results.xml
        env:
          DATABASE_URL: postgresql://test:test@localhost:5432/testdb

      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: test-results
          path: test-results.xml

  # ============ CD: 构建镜像并推送 ACR ============
  build:
    needs: test
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    outputs:
      image_tag: ${{ steps.meta.outputs.version }}

    steps:
      - uses: actions/checkout@v4

      - uses: docker/setup-buildx-action@v3

      - name: Login to ACR
        uses: docker/login-action@v3
        with:
          registry: ${{ env.ACR_REGISTRY }}
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}

      - name: Docker metadata
        id: meta
        uses: docker/metadata-action@v5
        with:
          images: ${{ env.ACR_REGISTRY }}/${{ env.ACR_NAMESPACE }}/${{ env.IMAGE_NAME }}
          tags: |
            type=sha,prefix=
            type=raw,value=latest

      - uses: docker/build-push-action@v5
        with:
          context: .
          push: true
          tags: ${{ steps.meta.outputs.tags }}
          labels: ${{ steps.meta.outputs.labels }}
          cache-from: type=gha
          cache-to: type=gha,mode=max

  # ============ CD: 部署 ============
  deploy:
    needs: build
    runs-on: ubuntu-latest
    environment: production
    permissions:
      id-token: write
      contents: read

    steps:
      - uses: actions/checkout@v4

      - name: Configure Alibaba Cloud credentials
        uses: aliyun/configure-aliyun@v1
        with:
          role-to-assume: acs:ram::${{ secrets.ALI_ACCOUNT_ID }}:role/github-actions-deploy
          region: cn-hangzhou

      - name: Deploy to ECS
        run: |
          # 通过 SSH 或 API 更新服务
          IMAGE="${{ env.ACR_REGISTRY }}/${{ env.ACR_NAMESPACE }}/${{ env.IMAGE_NAME }}:${{ needs.build.outputs.image_tag }}"
          echo "Deploying image: $IMAGE"
          # 实际部署逻辑...
```

---

## 7. Reusable Workflows（可复用工作流）

### 7.1 创建可复用 Workflow

```yaml
# .github/workflows/reusable-docker-build.yaml
name: Docker Build and Push

on:
  workflow_call:
    inputs:
      image_name:
        description: '镜像名称'
        required: true
        type: string
      registry:
        description: '镜像仓库地址'
        required: false
        type: string
        default: 'registry.cn-hangzhou.aliyuncs.com'
      push:
        description: '是否推送到仓库'
        required: false
        type: boolean
        default: true
    outputs:
      image_tag:
        description: '构建的镜像标签'
        value: ${{ jobs.build.outputs.image_tag }}
    secrets:
      registry_username:
        required: true
      registry_password:
        required: true

jobs:
  build:
    runs-on: ubuntu-latest
    outputs:
      image_tag: ${{ steps.meta.outputs.version }}
    steps:
      - uses: actions/checkout@v4

      - uses: docker/setup-buildx-action@v3

      - name: Login to Registry
        uses: docker/login-action@v3
        with:
          registry: ${{ inputs.registry }}
          username: ${{ secrets.registry_username }}
          password: ${{ secrets.registry_password }}

      - name: Docker metadata
        id: meta
        uses: docker/metadata-action@v5
        with:
          images: ${{ inputs.registry }}/${{ inputs.image_name }}
          tags: |
            type=sha,prefix=
            type=raw,value=latest,enable=${{ github.ref == 'refs/heads/main' }}

      - uses: docker/build-push-action@v5
        with:
          context: .
          push: ${{ inputs.push }}
          tags: ${{ steps.meta.outputs.tags }}
          labels: ${{ steps.meta.outputs.labels }}
          cache-from: type=gha
          cache-to: type=gha,mode=max
```

### 7.2 调用可复用 Workflow

```yaml
# .github/workflows/ci.yaml
name: CI

on:
  push:
    branches: [main]

jobs:
  build-api:
    uses: ./.github/workflows/reusable-docker-build.yaml
    with:
      image_name: my-namespace/api
    secrets:
      registry_username: ${{ secrets.ACR_USERNAME }}
      registry_password: ${{ secrets.ACR_PASSWORD }}

  build-frontend:
    uses: ./.github/workflows/reusable-docker-build.yaml
    with:
      image_name: my-namespace/frontend
    secrets:
      registry_username: ${{ secrets.ACR_USERNAME }}
      registry_password: ${{ secrets.ACR_PASSWORD }}

  deploy:
    needs: [build-api, build-frontend]
    runs-on: ubuntu-latest
    environment: production
    steps:
      - run: |
          echo "API image: ${{ needs.build-api.outputs.image_tag }}"
          echo "Frontend image: ${{ needs.build-frontend.outputs.image_tag }}"
```

### 7.3 跨仓库复用

```yaml
# 在 org 级别的公共仓库中定义 reusable workflow
# 其他仓库可以直接引用

# .github/workflows/ci.yaml
jobs:
  test:
    uses: my-org/shared-workflows/.github/workflows/python-test.yaml@main
    with:
      python-version: '3.12'
```

---

## 8. Composite Actions（组合动作）

### 8.1 创建 Composite Action

```yaml
# .github/actions/setup-project/action.yaml
name: 'Setup Project'
description: '设置项目环境：安装依赖、配置缓存'

inputs:
  python-version:
    description: 'Python 版本'
    required: false
    default: '3.12'
  install-dev:
    description: '是否安装开发依赖'
    required: false
    default: 'true'

outputs:
  cache-hit:
    description: '缓存是否命中'
    value: ${{ steps.pip-cache.outputs.cache-hit }}

runs:
  using: 'composite'
  steps:
    - name: Setup Python
      uses: actions/setup-python@v5
      with:
        python-version: ${{ inputs.python-version }}

    - name: Cache pip dependencies
      id: pip-cache
      uses: actions/cache@v4
      with:
        path: ~/.cache/pip
        key: ${{ runner.os }}-pip-${{ hashFiles('**/requirements*.txt') }}
        restore-keys: |
          ${{ runner.os }}-pip-

    - name: Install dependencies
      shell: bash
      run: |
        pip install --upgrade pip
        pip install -r requirements.txt
        if [ "${{ inputs.install-dev }}" = "true" ]; then
          pip install -r requirements-dev.txt
        fi

    - name: Verify installation
      shell: bash
      run: |
        python -c "import app; print('App version:', app.__version__)"
```

### 8.2 使用 Composite Action

```yaml
# .github/workflows/ci.yaml
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup project
        uses: ./.github/actions/setup-project
        with:
          python-version: '3.12'
          install-dev: 'true'

      - name: Run tests
        run: pytest

  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup project
        uses: ./.github/actions/setup-project
        with:
          install-dev: 'false'

      - name: Run linter
        run: ruff check .
```

### 8.3 Composite Action vs Reusable Workflow

| 特性 | Composite Action | Reusable Workflow |
|------|-----------------|-------------------|
| 复用粒度 | 步骤级别（steps） | Job/Workflow 级别 |
| 运行环境 | 在调用者的 Job 中运行 | 独立的 Job/Runner |
| 并行执行 | 不能独立并行 | 可以独立并行 |
| 适用场景 | 重复的步骤组合 | 完整的工作流逻辑 |
| 嵌套 | 可以嵌套 | 最多一层 |

---

## 9. 缓存策略深入

### 9.1 actions/cache 详解

```yaml
# 基本用法
- uses: actions/cache@v4
  with:
    path: |
      ~/.cache/pip
      ~/.cache/yarn
    key: ${{ runner.os }}-deps-${{ hashFiles('**/requirements.txt', '**/yarn.lock') }}
    restore-keys: |
      ${{ runner.os }}-deps-

# key 的组成：
# runner.os + 前缀 + 依赖文件 hash
# 确保依赖文件变化时缓存失效
```

### 9.2 GHA Cache for Docker

```yaml
# 使用 GitHub Actions Cache 加速 Docker 构建
- uses: docker/setup-buildx-action@v3

- uses: docker/build-push-action@v5
  with:
    context: .
    push: false
    cache-from: type=gha                    # 从 GHA cache 恢复
    cache-to: type=gha,mode=max             # 导出到 GHA cache

# mode=max 导出所有层的缓存，mode=min 仅导出最终镜像层
# GHA cache 限制：每个仓库 10GB，7 天未访问自动清理
```

### 9.3 依赖缓存对比

```yaml
# === Python pip ===
- uses: actions/setup-python@v5
  with:
    python-version: '3.12'
    cache: 'pip'                # 内置缓存支持！

# === Node.js npm/yarn/pnpm ===
- uses: actions/setup-node@v4
  with:
    node-version: '20'
    cache: 'npm'                # 支持 npm, yarn, pnpm

# === Go modules ===
- uses: actions/setup-go@v5
  with:
    go-version: '1.22'
    cache: true                 # 默认启用缓存

# === 自定义缓存 ===
- uses: actions/cache@v4
  with:
    path: .terraform/providers
    key: ${{ runner.os }}-terraform-${{ hashFiles('**/.terraform.lock.hcl') }}

# === 缓存未命中时的影响 ===
# 首次构建（无缓存）：pip install 可能需要 2-3 分钟
# 缓存命中：pip install 仅需 10-20 秒
```

---

## 10. Workflow 调试技巧

### 10.1 使用 act 本地运行

```bash
# 安装 act
# https://github.com/nektos/act
brew install act                    # macOS
curl -s https://raw.githubusercontent.com/nektos/act/master/install.sh | sudo bash  # Linux

# 本地运行 workflow
act                                 # 运行默认 workflow
act -j test                         # 运行指定 job
act -W .github/workflows/ci.yaml   # 指定 workflow 文件

# 使用不同大小的 runner 镜像
act -P ubuntu-latest=catthehacker/ubuntu:act-latest
act -P ubuntu-22.04=catthehacker/ubuntu:act-22.04

# 传入 secrets
act -s GITHUB_TOKEN=ghp_xxx -s ACR_USERNAME=myuser

# 使用 .secrets 文件
echo "GITHUB_TOKEN=ghp_xxx" > .secrets
echo "ACR_USERNAME=myuser" >> .secrets
act --secret-file .secrets

# Dry run（只打印不执行）
act -n
```

### 10.2 调试日志

```yaml
# 方法 1: 启用调试日志
# 在仓库 Settings → Secrets 中添加：
# ACTIONS_STEP_DEBUG: true
# ACTIONS_RUNNER_DEBUG: true

# 方法 2: 在 workflow 中使用 debug 输出
steps:
  - name: Debug info
    run: |
      echo "::debug::This is a debug message"
      echo "::notice::This is a notice message"
      echo "::warning::This is a warning message"
      echo "::error::This is an error message"

# 方法 3: 使用 group 组织输出
steps:
  - name: Build
    run: |
      echo "::group::Install dependencies"
      pip install -r requirements.txt
      echo "::endgroup::"
      echo "::group::Run tests"
      pytest -v
      echo "::endgroup::"
```

### 10.3 手动重试与调试

```bash
# 在 GitHub UI 中：
# 1. Actions → 选择失败的 workflow run
# 2. 查看失败 job 的日志
# 3. 点击 "Re-run failed jobs" 仅重试失败的 job
# 4. 或 "Re-run all jobs" 重新运行全部

# 使用 GitHub CLI
gh run list                              # 列出最近的 runs
gh run view <run-id>                     # 查看 run 详情
gh run view <run-id> --log              # 查看完整日志
gh run view <run-id> --log-failed       # 仅查看失败 job 的日志
gh run rerun <run-id>                   # 重新运行
gh run rerun <run-id> --failed          # 仅重新运行失败的
```

---

## 11. 更多部署模式

### 11.1 蓝绿部署

```yaml
# .github/workflows/blue-green-deploy.yaml
name: Blue-Green Deployment

on:
  workflow_dispatch:
    inputs:
      target_color:
        description: '部署到哪个颜色环境'
        required: true
        type: choice
        options: [blue, green]

env:
  ECS_HOST: ${{ secrets.ECS_HOST }}

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Deploy to ${{ inputs.target_color }} environment
        run: |
          COLOR=${{ inputs.target_color }}
          echo "Deploying to $COLOR environment..."
          
          # 部署到目标环境（非活跃环境）
          ssh ${{ secrets.ECS_HOST }} "
            cd /opt/myapp
            docker compose -f compose-${COLOR}.yaml pull
            docker compose -f compose-${COLOR}.yaml up -d
          "

      - name: Health check ${{ inputs.target_color }}
        run: |
          COLOR=${{ inputs.target_color }}
          PORT=$([ "$COLOR" = "blue" ] && echo "8081" || echo "8082")
          
          for i in $(seq 1 30); do
            if curl -sf "http://${{ secrets.ECS_HOST }}:${PORT}/health"; then
              echo "Health check passed!"
              exit 0
            fi
            echo "Waiting... ($i/30)"
            sleep 5
          done
          echo "Health check failed!"
          exit 1

      - name: Switch traffic
        run: |
          COLOR=${{ inputs.target_color }}
          echo "Switching Nginx to $COLOR..."
          
          ssh ${{ secrets.ECS_HOST }} "
            # 更新 Nginx upstream 指向新环境
            sed -i 's/server 127.0.0.1:808[12]/server 127.0.0.1:$([ "$COLOR" = "blue" ] && echo "8081" || echo "8082")/' \
              /etc/nginx/conf.d/myapp.conf
            nginx -t && nginx -s reload
          "
          
          echo "Traffic switched to $COLOR!"

      - name: Stop old environment
        run: |
          COLOR=${{ inputs.target_color }}
          OLD_COLOR=$([ "$COLOR" = "blue" ] && echo "green" || echo "blue")
          
          # 等待一段时间确认新环境稳定后停止旧环境
          sleep 60
          ssh ${{ secrets.ECS_HOST }} "
            docker compose -f compose-${OLD_COLOR}.yaml down
          "
          echo "Old $OLD_COLOR environment stopped"
```

### 11.2 金丝雀发布

```yaml
# .github/workflows/canary-deploy.yaml
name: Canary Deployment

on:
  workflow_dispatch:
    inputs:
      canary_weight:
        description: '金丝雀流量比例（%）'
        required: true
        default: '10'
        type: choice
        options: ['5', '10', '25', '50', '100']

jobs:
  deploy-canary:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Deploy canary version
        run: |
          ssh ${{ secrets.ECS_HOST }} "
            cd /opt/myapp
            # 启动金丝雀实例
            docker run -d --name canary \
              -p 8090:8080 \
              registry.cn-hangzhou.aliyuncs.com/ns/myapp:${{ github.sha }}
          "

      - name: Configure Nginx for canary
        run: |
          WEIGHT=${{ inputs.canary_weight }}
          
          ssh ${{ secrets.ECS_HOST }} "
            cat > /etc/nginx/conf.d/canary.conf << 'NGINX'
            upstream backend_stable {
              server 127.0.0.1:8080;
            }
            upstream backend_canary {
              server 127.0.0.1:8090;
            }
            
            # 使用 split_clients 按比例分流
            split_clients '\${request_id}' backend_canary {
              ${WEIGHT}%    backend_canary;
              *             backend_stable;
            }
            
            server {
              listen 80;
              location / {
                proxy_pass http://backend_canary;
              }
            }
            NGINX
            nginx -t && nginx -s reload
          "

      - name: Monitor canary
        run: |
          echo "Monitoring canary for 5 minutes..."
          for i in $(seq 1 60); do
            # 检查金丝雀实例健康状态
            STATUS=$(curl -sf http://${{ secrets.ECS_HOST }}:8090/health && echo "ok" || echo "fail")
            if [ "$STATUS" = "fail" ]; then
              echo "Canary unhealthy! Rolling back..."
              ssh ${{ secrets.ECS_HOST }} "docker rm -f canary"
              exit 1
            fi
            sleep 5
          done
          echo "Canary looks healthy!"

      - name: Promote or rollback
        run: |
          if [ "${{ inputs.canary_weight }}" = "100" ]; then
            echo "Promoting canary to production..."
            ssh ${{ secrets.ECS_HOST }} "
              docker stop stable && docker rm stable
              docker rename canary stable
              # 恢复标准 Nginx 配置
              rm /etc/nginx/conf.d/canary.conf
              nginx -s reload
            "
          else
            echo "Canary at ${{ inputs.canary_weight }}%, monitoring continues..."
          fi
```

---

## 12. 多环境管理

### 12.1 完整的多环境配置

```yaml
# .github/workflows/multi-env.yaml
name: Multi-Environment Deployment

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

env:
  ACR_REGISTRY: registry.cn-hangzhou.aliyuncs.com
  IMAGE_NAME: myapp

jobs:
  # === 确定环境 ===
  determine-env:
    runs-on: ubuntu-latest
    outputs:
      environment: ${{ steps.env.outputs.environment }}
      deploy: ${{ steps.env.outputs.deploy }}
    steps:
      - id: env
        run: |
          if [[ "${{ github.ref }}" == "refs/heads/main" ]]; then
            echo "environment=production" >> $GITHUB_OUTPUT
            echo "deploy=true" >> $GITHUB_OUTPUT
          elif [[ "${{ github.ref }}" == "refs/heads/develop" ]]; then
            echo "environment=staging" >> $GITHUB_OUTPUT
            echo "deploy=true" >> $GITHUB_OUTPUT
          else
            echo "environment=dev" >> $GITHUB_OUTPUT
            echo "deploy=false" >> $GITHUB_OUTPUT
          fi

  # === 测试（所有环境都执行） ===
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: '3.12'
          cache: 'pip'
      - run: pip install -r requirements.txt
      - run: pytest

  # === 构建镜像（PR 和 push 都构建） ===
  build:
    needs: [test, determine-env]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3

      - name: Login to ACR
        if: github.event_name == 'push'
        uses: docker/login-action@v3
        with:
          registry: ${{ env.ACR_REGISTRY }}
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}

      - uses: docker/build-push-action@v5
        with:
          context: .
          push: ${{ github.event_name == 'push' }}
          tags: |
            ${{ env.ACR_REGISTRY }}/ns/${{ env.IMAGE_NAME }}:${{ github.sha }}
            ${{ env.ACR_REGISTRY }}/ns/${{ env.IMAGE_NAME }}:${{ needs.determine-env.outputs.environment }}
          cache-from: type=gha
          cache-to: type=gha,mode=max

  # === 部署到 Staging ===
  deploy-staging:
    needs: [build, determine-env]
    if: needs.determine-env.outputs.environment == 'staging'
    runs-on: ubuntu-latest
    environment: staging
    steps:
      - name: Deploy to staging
        run: |
          echo "Deploying ${{ github.sha }} to staging..."
          # 部署到 staging ECS

      - name: Run smoke tests
        run: |
          echo "Running smoke tests against staging..."
          curl -sf https://staging.example.com/health

  # === 部署到 Production ===
  deploy-production:
    needs: [build, determine-env]
    if: needs.determine-env.outputs.environment == 'production'
    runs-on: ubuntu-latest
    environment:
      name: production
      url: https://www.example.com
    steps:
      - name: Deploy to production
        run: |
          echo "Deploying ${{ github.sha }} to production..."
          # 部署到 production ECS
```

### 12.2 Environment 配置建议

```
Settings → Environments

dev:
  - 无保护规则（自动部署）
  - 无分支限制

staging:
  - 仅允许 develop 分支
  - 无审批要求

production:
  - 仅允许 main 分支
  - 需要 1 人审批
  - 可以设置等待时间（如工作时间内才能部署）
```

---

## 13. Workflow 安全最佳实践

### 13.1 固定 Actions 版本（Pin by SHA）

```yaml
# 不安全：使用 tag（tag 可以被移动到不同的 commit）
steps:
  - uses: actions/checkout@v4

# 安全：使用 commit SHA
steps:
  - uses: actions/checkout@b4ffde65f46336ab88eb53be808477a3936bae11  # v4.1.1

# 推荐：使用 Dependabot 自动更新 SHA
# .github/dependabot.yaml
version: 2
updates:
  - package-ecosystem: "github-actions"
    directory: "/"
    schedule:
      interval: "weekly"
```

### 13.2 限制 Permissions

```yaml
# 全局最小权限
permissions:
  contents: read            # 默认只需要读权限

jobs:
  build:
    permissions:
      contents: read        # Job 级别覆盖
    steps:
      - uses: actions/checkout@v4

  deploy:
    permissions:
      contents: read
      id-token: write       # 仅需要 OIDC 的 job
      packages: write       # 仅需要推送包的 job
```

### 13.3 OIDC 深入

```yaml
# 限制 OIDC token 只能从特定分支/环境使用
# 在阿里云 RAM 角色的信任策略中：
# {
#   "Statement": [
#     {
#       "Effect": "Allow",
#       "Action": "sts:AssumeRole",
#       "Principal": {
#         "Federated": [
#           "acs:ram::<account-id>:oidc-provider/github-actions"
#         ]
#       },
#       "Condition": {
#         "StringEquals": {
#           "token.actions.githubusercontent.com:sub": [
#             "repo:my-org/my-repo:ref:refs/heads/main",
#             "repo:my-org/my-repo:environment:production"
#           ]
#         }
#       }
#     }
#   ]
# }

# 这样可以确保：
# 1. 只有指定仓库的 workflow 能使用该角色
# 2. 只有 main 分支能部署到 production
# 3. 只有标记了 production environment 的 job 能使用
```

### 13.4 其他安全实践

```yaml
# 1. 不要在日志中输出 secrets
steps:
  - name: Bad - 可能泄露 secret
    run: echo "Token is ${{ secrets.MY_TOKEN }}"  # 危险！

  - name: Good - 使用 mask
    run: |
      echo "::add-mask::${{ secrets.MY_TOKEN }}"
      echo "Token is masked"

# 2. 限制 workflow 的并发执行
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

# 3. 使用 environment protection rules
# - 要求审批
# - 限制分支
# - 限制时间窗口

# 4. 定期审计 workflow 权限
# gh api repos/{owner}/{repo}/actions/permissions
```

---

## 14. 成本优化

### 14.1 减少 Minutes 消耗

```yaml
# 1. 使用路径过滤，避免不必要的触发
on:
  push:
    paths:
      - 'src/**'
      - 'requirements.txt'
      - '!docs/**'
      - '!*.md'

# 2. 使用缓存减少构建时间
- uses: actions/cache@v4
  with:
    path: ~/.cache/pip
    key: ${{ runner.os }}-pip-${{ hashFiles('**/requirements.txt') }}

# 3. 使用 matrix 策略合并相似 job
# 不好：3 个独立 job
# jobs:
#   test-py310: ...
#   test-py311: ...
#   test-py312: ...

# 好：一个 matrix job
jobs:
  test:
    strategy:
      matrix:
        python-version: ['3.10', '3.11', '3.12']

# 4. 跳过 PR 中不必要的完整测试
on:
  pull_request:
    paths:
      - 'src/**'
      - 'tests/**'

# 5. 使用 workflow_dispatch 替代 schedule（按需运行而非定时）
# 6. 使用 concurrency 取消过时的运行
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

### 14.2 自托管 Runner 成本对比

```bash
# GitHub-hosted Runner 成本：
# - 免费额度：2,000 minutes/月（Free plan）
# - 超出后：$0.008/minute（Linux）
# - 月均 500 次构建 × 10 分钟 = 5,000 minutes
# - 超出部分：3,000 × $0.008 = $24/月

# Self-hosted Runner 成本（阿里云 ECS）：
# - ecs.t6-c1m2.large（2vCPU 4GB）：约 ¥150/月
# - 可以 24/7 运行，无 minutes 限制
# - 适合高频构建（日均 20+ 次）

# 成本平衡点：
# - 月构建量 < 200 次：使用 GitHub-hosted
# - 月构建量 200-500 次：考虑自托管
# - 月构建量 > 500 次：强烈建议自托管
```

```yaml
# 混合使用策略
jobs:
  # CI 测试使用 GitHub-hosted（隔离性好）
  test:
    runs-on: ubuntu-latest

  # 部署使用 Self-hosted（可以访问内网资源）
  deploy:
    runs-on: self-hosted
    environment: production
```

---

## 15. 实际项目 Workflow 示例

### 15.1 Go 项目

```yaml
# .github/workflows/go-ci.yaml
name: Go CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-go@v5
        with:
          go-version: '1.22'

      - name: Run tests
        run: |
          go test -v -race -coverprofile=coverage.txt -covermode=atomic ./...

      - name: Upload coverage
        uses: actions/upload-artifact@v4
        with:
          name: coverage
          path: coverage.txt

  build:
    needs: test
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-go@v5
        with:
          go-version: '1.22'

      - name: Build binary
        run: |
          CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
          go build -ldflags="-s -w -X main.version=${{ github.sha }}" \
          -o app ./cmd/server

      - uses: docker/setup-buildx-action@v3
      - uses: docker/login-action@v3
        with:
          registry: registry.cn-hangzhou.aliyuncs.com
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}

      - uses: docker/build-push-action@v5
        with:
          context: .
          push: true
          tags: |
            registry.cn-hangzhou.aliyuncs.com/ns/app:${{ github.sha }}
            registry.cn-hangzhou.aliyuncs.com/ns/app:latest
          cache-from: type=gha
          cache-to: type=gha,mode=max
```

### 15.2 Python 项目

```yaml
# .github/workflows/python-ci.yaml
name: Python CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: '3.12'
      - run: pip install ruff mypy
      - run: ruff check .
      - run: mypy src/

  test:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        python-version: ['3.10', '3.11', '3.12']
    services:
      postgres:
        image: postgres:16-alpine
        env:
          POSTGRES_USER: test
          POSTGRES_PASSWORD: test
          POSTGRES_DB: testdb
        ports: ['5432:5432']
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: ${{ matrix.python-version }}
          cache: 'pip'
      - run: pip install -r requirements.txt -r requirements-dev.txt
      - run: pytest --cov=app --cov-report=xml
        env:
          DATABASE_URL: postgresql://test:test@localhost:5432/testdb

  build-and-push:
    needs: [lint, test]
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3
      - uses: docker/login-action@v3
        with:
          registry: registry.cn-hangzhou.aliyuncs.com
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}
      - uses: docker/build-push-action@v5
        with:
          context: .
          push: true
          tags: registry.cn-hangzhou.aliyuncs.com/ns/app:${{ github.sha }}
          cache-from: type=gha
          cache-to: type=gha,mode=max
```

### 15.3 Node.js 项目

```yaml
# .github/workflows/node-ci.yaml
name: Node.js CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  lint-and-test:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        node-version: [18, 20, 22]
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: ${{ matrix.node-version }}
          cache: 'npm'

      - run: npm ci
      - run: npm run lint
      - run: npm run test:ci
      - run: npm run build
        if: matrix.node-version == 20

  build-and-push:
    needs: lint-and-test
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3
      - uses: docker/login-action@v3
        with:
          registry: registry.cn-hangzhou.aliyuncs.com
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}
      - uses: docker/build-push-action@v5
        with:
          context: .
          push: true
          tags: registry.cn-hangzhou.aliyuncs.com/ns/app:${{ github.sha }}
          cache-from: type=gha
          cache-to: type=gha,mode=max
```

---

## 16. Self-hosted Runner

```bash
# 在 ECS 上安装 Self-hosted Runner
# GitHub → Settings → Actions → Runners → New self-hosted runner

# 下载并配置
mkdir actions-runner && cd actions-runner
curl -o actions-runner.tar.xz -L https://github.com/actions/runner/releases/download/v2.314.1/actions-runner-linux-x64-2.314.1.tar.xz
tar xzf actions-runner.tar.xz
./config.sh --url https://github.com/your-org/your-repo --token <token>
./run.sh

# 安装为系统服务
sudo ./svc.sh install
sudo ./svc.sh start
```

```yaml
# 使用 self-hosted runner
jobs:
  deploy:
    runs-on: self-hosted
    steps:
      - run: echo "Running on my ECS"
```

---

## 17. 动手实验

### Lab 1: 完整 CI 流水线

编写 GitHub Actions Workflow：代码提交 → 运行测试 → 构建 Docker 镜像 → 推送 ACR。

详见 [labs/01-ci-pipeline.md](labs/01-ci-pipeline.md)

### Lab 2: Reusable Workflow 实践

创建一个可复用的 Docker 构建 Workflow，在多个项目中调用。

### Cloud Lab: OIDC + 自动部署

配置 OIDC 免密钥访问阿里云，实现 GitHub Actions 自动部署到 ECS。

详见 [cloud-lab/oidc-deploy.md](cloud-lab/oidc-deploy.md)

---

## 下一步

- 自测清单 → [checkpoint.md](checkpoint.md)
- 下一模块 → [Module 08: Kubernetes 核心](../08-kubernetes/)
