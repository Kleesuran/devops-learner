# Lab 01: 完整 CI 流水线

> 预计时间：60-90 分钟

## 实验目标

在本实验中，你将：
- 编写一个完整的 GitHub Actions CI 流水线
- 实现代码推送后自动执行 lint 和测试
- 使用 Matrix 策略并行测试多个 Python 版本
- 构建 Docker 镜像并推送到阿里云 ACR
- 配置依赖缓存加速构建
- 上传测试报告作为 Artifact

---

## 前置条件

1. 一个 GitHub 仓库（公开或私有均可）
2. 阿里云容器镜像服务（ACR）账号，已创建命名空间和镜像仓库
3. 本地安装 Git、Docker、Python 3.10+
4. 基本的 GitHub Actions 和 Docker 知识（参考 Module 07 README）

---

## 步骤 1: 准备示例项目

创建一个简单的 Python 项目作为 CI 目标。

```bash
# 初始化项目
mkdir ci-lab && cd ci-lab
git init
mkdir -p app tests .github/workflows
```

创建应用代码 `app/main.py`：

```python
"""示例应用入口"""


def add(a: int, b: int) -> int:
    """两数相加"""
    return a + b


def divide(a: float, b: float) -> float:
    """除法，处理除零情况"""
    if b == 0:
        raise ValueError("Cannot divide by zero")
    return a / b


def main():
    print(f"1 + 2 = {add(1, 2)}")
    print(f"10 / 3 = {divide(10, 3):.2f}")


if __name__ == "__main__":
    main()
```

创建测试文件 `tests/test_main.py`：

```python
import pytest
from app.main import add, divide


def test_add():
    assert add(1, 2) == 3
    assert add(-1, 1) == 0
    assert add(0, 0) == 0


def test_divide():
    assert divide(10, 2) == 5.0
    assert divide(7, 2) == 3.5


def test_divide_by_zero():
    with pytest.raises(ValueError, match="Cannot divide by zero"):
        divide(1, 0)
```

创建 `requirements.txt`：

```
pytest>=7.0
pytest-cov>=4.0
```

创建 `requirements-dev.txt`：

```
ruff>=0.4.0
mypy>=1.8.0
```

创建 `Dockerfile`：

```dockerfile
FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/ ./app/

EXPOSE 8080

CMD ["python", "-m", "app.main"]
```

初始化 Git 并提交：

```bash
git add .
git commit -m "Initial commit: sample Python project"
```

---

## 步骤 2: 编写 CI Workflow

创建 `.github/workflows/ci.yaml`：

```yaml
name: CI Pipeline

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

# 同一分支的新 push 会取消正在运行的 workflow
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

env:
  ACR_REGISTRY: registry.cn-hangzhou.aliyuncs.com
  ACR_NAMESPACE: your-namespace       # 替换为你的 ACR 命名空间
  IMAGE_NAME: ci-lab-app

jobs:
  # ==================== Lint ====================
  lint:
    name: Code Lint
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-python@v5
        with:
          python-version: '3.12'

      - name: Cache pip
        uses: actions/cache@v4
        with:
          path: ~/.cache/pip
          key: ${{ runner.os }}-lint-${{ hashFiles('requirements-dev.txt') }}
          restore-keys: |
            ${{ runner.os }}-lint-

      - name: Install lint tools
        run: pip install -r requirements-dev.txt

      - name: Run ruff
        run: ruff check .

      - name: Run mypy
        run: mypy app/

  # ==================== Test (Matrix) ====================
  test:
    name: Test (Python ${{ matrix.python-version }})
    runs-on: ubuntu-latest
    needs: lint                     # lint 通过后才运行测试

    strategy:
      matrix:
        python-version: ['3.10', '3.11', '3.12']
      fail-fast: false              # 一个版本失败不取消其他

    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-python@v5
        with:
          python-version: ${{ matrix.python-version }}
          cache: 'pip'              # 内置缓存

      - name: Install dependencies
        run: |
          pip install --upgrade pip
          pip install -r requirements.txt
          pip install pytest-cov

      - name: Run tests with coverage
        run: |
          pytest tests/ \
            --cov=app \
            --cov-report=xml:coverage.xml \
            --cov-report=term \
            --junitxml=test-results.xml \
            -v

      - name: Upload test results
        uses: actions/upload-artifact@v4
        if: always()                # 即使测试失败也上传
        with:
          name: test-results-py${{ matrix.python-version }}
          path: |
            test-results.xml
            coverage.xml
          retention-days: 7

  # ==================== Build & Push ====================
  build:
    name: Build & Push Image
    runs-on: ubuntu-latest
    needs: test                     # 所有版本测试通过后才构建
    # PR 不推送镜像，仅构建验证
    if: github.event_name == 'push'

    outputs:
      image_tag: ${{ steps.meta.outputs.version }}

    steps:
      - uses: actions/checkout@v4

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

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
            type=raw,value=latest,enable=${{ github.ref == 'refs/heads/main' }}

      - name: Build and push
        uses: docker/build-push-action@v5
        with:
          context: .
          push: true
          tags: ${{ steps.meta.outputs.tags }}
          labels: ${{ steps.meta.outputs.labels }}
          # 使用 GHA cache 加速 Docker 构建
          cache-from: type=gha
          cache-to: type=gha,mode=max
```

---

## 步骤 3: 配置 Secrets

在 GitHub 仓库中添加以下 Secrets：

```
Settings → Secrets and variables → Actions → New repository secret
```

需要添加的 Secrets：

| Secret 名称 | 说明 |
|---|---|
| `ACR_USERNAME` | 阿里云 ACR 登录用户名（通常是阿里云账号全名） |
| `ACR_PASSWORD` | 阿里云 ACR 登录密码 |

> **安全提示**：如果使用 OIDC 方式（参考 Cloud Lab），可以避免存储长期凭证。

---

## 步骤 4: 提交代码并触发流水线

```bash
# 推送到 main 分支
git push origin main

# 或者创建 PR 触发 CI（PR 模式仅构建不推送）
git checkout -b feature/test-ci
git push origin feature/test-ci
# 然后在 GitHub 上创建 Pull Request
```

---

## 步骤 5: 查看运行结果

在 GitHub 仓库中：

```
Actions → 选择对应的 workflow run → 查看各 Job 详情
```

重点观察：
- **lint job**：ruff 和 mypy 是否通过
- **test job**：三个 Python 版本是否并行运行
- **build job**：Docker 镜像是否成功推送到 ACR

使用 GitHub CLI 查看：

```bash
# 列出 workflow runs
gh run list

# 查看某个 run 的详情
gh run view <run-id>

# 查看失败 job 的日志
gh run view <run-id> --log-failed
```

---

## 验证方法

1. **Lint 通过**：在 Actions 页面看到 lint job 显示绿色对勾
2. **Matrix 测试**：确认 3 个 Python 版本（3.10、3.11、3.12）的 test job 全部通过
3. **Artifact 上传**：在 workflow run 页面底部能看到上传的 test-results 文件
4. **镜像推送**：登录阿里云 ACR 控制台，确认镜像已存在

```bash
# 验证镜像是否推送成功（本地执行）
docker pull registry.cn-hangzhou.aliyuncs.com/your-namespace/ci-lab-app:latest
docker run --rm registry.cn-hangzhou.aliyuncs.com/your-namespace/ci-lab-app:latest
```

---

## 思考题

1. **缓存机制**：`actions/cache` 的 `key` 和 `restore-keys` 有什么区别？如果 `requirements.txt` 发生变化，缓存会怎样？

2. **Matrix 策略**：`fail-fast: false` 和 `fail-fast: true` 的区别是什么？在什么场景下你会选择 `true`？

3. **条件执行**：`build` job 中的 `if: github.event_name == 'push'` 起什么作用？如果去掉会怎样？

4. **依赖关系**：`needs` 关键字如何控制 job 的执行顺序？如果 `lint` 失败，`test` 和 `build` 会运行吗？

5. **安全性**：为什么不应该把 ACR 密码直接写在 workflow 文件中？除了 Repository Secrets，还有什么更安全的方案？

---

## 清理步骤

```bash
# 1. 删除测试用的 workflow runs（可选，在 GitHub UI 中操作）
# Actions → 选择 workflow → 右上角 "..." → Delete all runs

# 2. 删除 ACR 中的测试镜像
# 阿里云控制台 → 容器镜像服务 → 找到对应仓库 → 删除测试镜像

# 3. 如果不再需要，删除整个测试仓库
# rm -rf ci-lab
```
