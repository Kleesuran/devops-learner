# Cloud Lab: ACR 镜像管理

## 实验目标

完成本实验后，你将能够：
- 创建和配置阿里云 ACR（Container Registry）个人版实例
- 推送和拉取 Docker 镜像到 ACR
- 配置镜像生命周期规则自动清理旧版本
- 启用和使用镜像安全扫描功能
- 配置镜像同步到不同地域
- 使用阿里云 CLI 管理 ACR 资源

## 前置条件

- 阿里云账号（已完成实名认证）
- 本地已安装 Docker
- 了解 Docker 镜像构建基础（完成 Lab 01）
- 了解 Docker 镜像标签策略

## 费用说明

ACR 个人版实例**免费**，但会产生以下费用：
- 镜像存储费用：按实际存储量计费（约 0.12 元/GB/月）
- 网络流量费用：公网出流量收费（约 0.8 元/GB）
- 本实验预计费用：< 1 元

---

## 步骤 1: 创建 ACR 个人版实例

### 1.1 登录阿里云控制台

访问容器镜像服务控制台：

```
https://cr.console.aliyun.com/
```

### 1.2 选择地域

在顶部菜单栏选择地域（建议选择离你最近的地域）：
- 华东1（杭州）
- 华东2（上海）
- 华北2（北京）
- 华南1（深圳）

### 1.3 创建命名空间

1. 在左侧导航栏选择「实例列表」
2. 点击「个人版实例」
3. 如果是首次使用，点击「创建个人版实例」
4. 设置登录密码（用于 docker login）
5. 点击「命名空间」→「创建命名空间」
6. 输入命名空间名称（例如：`devops-learner`）
7. 点击「确定」

### 1.4 创建镜像仓库

1. 点击「镜像仓库」→「创建镜像仓库」
2. 选择命名空间：`devops-learner`
3. 填写仓库名称：`flask-app`
4. 选择仓库类型：本地仓库
5. 点击「创建仓库」

### 1.5 记录仓库信息

创建完成后，记录以下信息：

```
地域：cn-hangzhou（示例）
命名空间：devops-learner
仓库名称：flask-app
完整路径：registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app
```

---

## 步骤 2: 推送镜像到 ACR

### 2.1 登录 ACR

```bash
# 登录 ACR（输入设置的用户名和密码）
docker login --username=<你的阿里云用户名> registry.cn-hangzhou.aliyuncs.com

# 也可以使用 RAM 用户
docker login --username=<RAM用户名>@<主账号ID> registry.cn-hangzhou.aliyuncs.com
```

### 2.2 准备测试镜像

如果之前没有镜像，创建一个简单的测试镜像：

```bash
mkdir -p ~/acr-lab && cd ~/acr-lab
```

创建 `app.py`：

```python
from flask import Flask

app = Flask(__name__)

@app.route('/')
def hello():
    return "Hello from ACR!"

@app.route('/health')
def health():
    return {"status": "healthy"}, 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
```

创建 `requirements.txt`：

```
Flask==3.0.0
```

创建 `Dockerfile`：

```dockerfile
FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
    CMD curl -f http://localhost:5000/health || exit 1

CMD ["python", "app.py"]
```

构建镜像：

```bash
docker build -t flask-app:v1.0.0 .
```

### 2.3 打标签并推送

```bash
# 打标签（格式：registry/namespace/repository:tag）
docker tag flask-app:v1.0.0 registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.0.0

# 推送镜像
docker push registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.0.0
```

推送更多版本：

```bash
# 构建新版本
docker build -t flask-app:v1.1.0 .
docker tag flask-app:v1.1.0 registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.1.0
docker push registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.1.0

# 推送 latest 标签
docker tag flask-app:v1.1.0 registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:latest
docker push registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:latest
```

### 2.4 验证推送结果

1. 在 ACR 控制台刷新页面
2. 点击「镜像仓库」→「flask-app」
3. 点击「镜像版本」标签
4. 应该看到推送的所有版本：v1.0.0、v1.1.0、latest

### 2.5 拉取镜像测试

```bash
# 删除本地镜像
docker rmi registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.0.0

# 从 ACR 拉取
docker pull registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.0.0

# 运行测试
docker run -d -p 5000:5000 --name acr-test \
    registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.0.0

curl http://localhost:5000/
docker stop acr-test && docker rm acr-test
```

---

## 步骤 3: 配置镜像生命周期规则

### 3.1 推送多个版本

模拟生产环境，推送多个版本：

```bash
# 推送 v1.0.0 到 v1.5.0
for i in {0..5}; do
    docker build -t flask-app:v1.$i.0 .
    docker tag flask-app:v1.$i.0 registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.$i.0
    docker push registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.$i.0
done
```

### 3.2 创建生命周期规则

1. 在 ACR 控制台，进入「flask-app」仓库
2. 点击「镜像版本管理」→「版本清理规则」
3. 点击「创建规则」
4. 配置规则：
   - 规则名称：`keep-latest-3`
   - 匹配方式：正则匹配
   - 正则表达式：`v1\..*`
   - 保留策略：保留最近 3 个版本
   - 执行周期：每天
5. 点击「确定」

### 3.3 手动触发清理

1. 在「版本清理规则」页面
2. 点击刚创建的规则右侧的「执行」
3. 等待执行完成
4. 查看「镜像版本」标签，应该只保留了最近 3 个版本

### 3.4 使用阿里云 CLI 管理

安装阿里云 CLI：

```bash
# macOS
brew install aliyun-cli

# Linux
curl -fsSL https://aliyun-cli.oss-cn-hangzhou.aliyuncs.com/install.sh | bash
```

配置 CLI：

```bash
aliyun configure
# 输入 AccessKey ID 和 AccessKey Secret
```

使用 CLI 查看镜像版本：

```bash
# 列出镜像仓库
aliyun cr GetRepoList \
    --RepoNamespace devops-learner

# 列出镜像标签
aliyun cr GetRepoTags \
    --RepoNamespace devops-learner \
    --RepoName flask-app
```

---

## 步骤 4: 启用镜像安全扫描

### 4.1 启用扫描功能

1. 在 ACR 控制台，进入「flask-app」仓库
2. 点击「镜像安全扫描」标签
3. 如果是首次使用，点击「立即启用」
4. 等待扫描完成

### 4.2 查看扫描结果

1. 在「镜像安全扫描」页面
2. 可以看到每个版本的扫描结果
3. 点击具体版本查看详细信息：
   - 漏洞数量（严重、高危、中危、低危）
   - 漏洞详情（CVE 编号、影响范围、修复建议）

### 4.3 手动触发扫描

```bash
# 使用阿里云 CLI 触发扫描
aliyun cr CreateRepoBuildRule \
    --RepoNamespace devops-learner \
    --RepoName flask-app \
    --BuildRule '{
        "ruleType": "SCAN",
        "scanType": "VULNERABILITY"
    }'
```

### 4.4 配置扫描策略

1. 在仓库页面，点击「镜像安全扫描」
2. 点击「扫描设置」
3. 配置：
   - 自动扫描：启用
   - 触发时机：镜像推送后自动扫描
   - 扫描范围：所有镜像版本
4. 保存设置

### 4.5 使用 Trivy 本地扫描

在推送前本地扫描：

```bash
# 安装 Trivy（如果未安装）
curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin

# 扫描镜像
trivy image --severity HIGH,CRITICAL flask-app:v1.0.0

# 生成报告
trivy image --format json --output scan-report.json flask-app:v1.0.0
```

---

## 步骤 5: 配置镜像同步

### 5.1 创建其他地域的仓库

1. 切换到另一个地域（例如：华北2-北京）
2. 创建命名空间：`devops-learner`
3. 创建镜像仓库：`flask-app`

### 5.2 配置同步规则

1. 回到源地域（华东1-杭州）
2. 进入「flask-app」仓库
3. 点击「镜像同步」标签
4. 点击「创建同步规则」
5. 配置：
   - 目标地域：华北2（北京）
   - 目标命名空间：devops-learner
   - 目标仓库：flask-app
   - 同步策略：推送后自动同步
   - 同步版本：所有版本（或指定正则）
6. 点击「确定」

### 5.3 测试同步

```bash
# 推送新版本到杭州
docker build -t flask-app:v2.0.0 .
docker tag flask-app:v2.0.0 registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v2.0.0
docker push registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v2.0.0

# 等待几分钟后，在北京地域查看
# 切换到华北2（北京）控制台
# 应该看到 v2.0.0 已同步
```

从北京地域拉取：

```bash
docker pull registry.cn-beijing.aliyuncs.com/devops-learner/flask-app:v2.0.0
```

---

## 步骤 6: 配置镜像加速器

### 6.1 获取加速器地址

1. 在 ACR 控制台，点击左侧「镜像加速器」
2. 复制加速器地址（格式：`https://xxxxx.mirror.aliyuncs.com`）

### 6.2 配置 Docker Daemon

编辑 `/etc/docker/daemon.json`（如果不存在则创建）：

```json
{
  "registry-mirrors": [
    "https://xxxxx.mirror.aliyuncs.com"
  ],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
```

重启 Docker：

```bash
sudo systemctl daemon-reload
sudo systemctl restart docker
```

验证配置：

```bash
docker info | grep -A 5 "Registry Mirrors"
```

---

## 验证方法

### 1. 检查镜像推送

```bash
# 列出本地镜像
docker images | grep registry.cn-hangzhou.aliyuncs.com

# 验证可以拉取
docker pull registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:v1.0.0
```

### 2. 检查生命周期规则

在 ACR 控制台查看：
- 镜像版本数量是否符合保留策略
- 清理规则执行日志

### 3. 检查安全扫描

在 ACR 控制台查看：
- 安全扫描是否已启用
- 扫描结果是否显示漏洞信息
- 高危和严重漏洞数量

### 4. 检查镜像同步

```bash
# 从目标地域拉取
docker pull registry.cn-beijing.aliyuncs.com/devops-learner/flask-app:v2.0.0
```

### 5. 检查镜像加速器

```bash
# 拉取公共镜像，观察速度
docker pull nginx:latest
# 应该比未配置加速器时快很多
```

---

## 思考题

1. **为什么需要镜像生命周期管理？** 在生产环境中，如果不清理旧镜像会造成什么问题？

2. **镜像安全扫描的漏洞来源有哪些？** 如何区分操作系统漏洞和应用依赖漏洞？

3. **镜像同步的应用场景有哪些？** 在多地域部署时，如何利用镜像同步提高部署速度？

4. **为什么需要镜像加速器？** 它的工作原理是什么？与 CDN 有什么区别？

5. **如何设计一个完整的镜像标签策略？** 结合语义化版本、Git SHA、构建时间等因素。

6. **ACR 个人版和企业版有什么区别？** 在什么场景下需要升级到企业版？

---

## 清理步骤

### 删除 ACR 资源

1. 在 ACR 控制台，进入镜像仓库
2. 删除所有镜像版本
3. 删除镜像仓库
4. 删除命名空间（可选）

### 删除本地镜像

```bash
# 删除所有 ACR 镜像
docker rmi $(docker images --filter=reference="registry.cn-*.aliyuncs.com/*" -q)

# 删除本地构建的镜像
docker rmi flask-app:v1.0.0 flask-app:v1.1.0 flask-app:v2.0.0

# 删除实验目录（可选）
cd ~ && rm -rf ~/acr-lab
```

### 删除阿里云 CLI 配置

```bash
rm -rf ~/.aliyun
```

---

## 进阶挑战

1. 配置 GitHub Actions 自动构建并推送到 ACR
2. 使用 ACR 企业版配置 P2P 加速
3. 配置镜像签名和验证（使用 cosign）
4. 实现多架构镜像构建（amd64 + arm64）
5. 配置 ACR 触发器，在镜像推送后触发函数计算

```yaml
# GitHub Actions 示例
name: Build and Push to ACR

on:
  push:
    branches: [main]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Login to ACR
        uses: docker/login-action@v2
        with:
          registry: registry.cn-hangzhou.aliyuncs.com
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}

      - name: Build and push
        uses: docker/build-push-action@v4
        with:
          push: true
          tags: |
            registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:${{ github.sha }}
            registry.cn-hangzhou.aliyuncs.com/devops-learner/flask-app:latest
```
