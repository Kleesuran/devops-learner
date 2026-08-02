# Lab 02: 容器安全加固

## 实验目标

完成本实验后，你将能够：
- 识别 Dockerfile 中的安全隐患
- 配置非 root 用户运行容器
- 删除不必要的工具减小攻击面
- 添加 HEALTHCHECK 监控容器健康状态
- 使用 Trivy 扫描镜像漏洞并修复
- 实施容器运行时安全最佳实践

## 前置条件

- 已完成 Lab 01（构建优化的 Docker 镜像）
- 了解 Linux 用户和权限基础
- 了解常见的安全漏洞类型

## 实验环境准备

创建实验目录：

```bash
mkdir -p ~/docker-security-lab && cd ~/docker-security-lab
```

### 准备存在安全问题的应用

创建 `app.py`：

```python
from flask import Flask, request, jsonify
import subprocess
import os

app = Flask(__name__)

@app.route('/')
def home():
    return "Welcome to insecure app!"

@app.route('/ping')
def ping():
    # 不安全的实现：命令注入风险
    host = request.args.get('host', 'localhost')
    result = subprocess.run(f"ping -c 1 {host}", shell=True, capture_output=True, text=True)
    return jsonify({"output": result.stdout})

@app.route('/health')
def health():
    return jsonify({"status": "healthy"}), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
```

创建 `requirements.txt`：

```
Flask==2.3.0
requests==2.28.0
```

---

## 步骤 1: 分析不安全的 Dockerfile

创建 `Dockerfile.insecure`：

```dockerfile
# 存在多个安全问题的 Dockerfile
FROM ubuntu:latest

# 问题 1: 使用 latest 标签，不可追溯
# 问题 2: 使用完整的基础镜像，包含大量不必要的工具

RUN apt-get update && apt-get install -y \
    python3 \
    python3-pip \
    vim \
    telnet \
    curl \
    wget \
    net-tools \
    nmap \
    && rm -rf /var/lib/apt/lists/*

# 问题 3: 安装了不必要的工具（vim, telnet, nmap）
# 问题 4: 没有清理 apt 缓存

WORKDIR /app

COPY . .

RUN pip3 install -r requirements.txt

# 问题 5: 以 root 用户运行（默认）
# 问题 6: 没有 HEALTHCHECK
# 问题 7: 没有固定依赖版本

EXPOSE 5000

CMD ["python3", "app.py"]
```

构建不安全的镜像：

```bash
docker build -f Dockerfile.insecure -t insecure-app:latest .
```

### 安全检查清单

```bash
# 1. 检查是否以 root 运行
docker run --rm insecure-app:latest whoami
# 输出: root

# 2. 检查镜像大小
docker images insecure-app:latest
# 输出: 约 800MB

# 3. 检查包含的工具
docker run --rm insecure-app:latest sh -c "which vim telnet nmap"
# 输出: 显示这些工具的路径

# 4. 检查基础镜像版本
docker inspect insecure-app:latest | grep -i "org.opencontainers.image"
# 输出: 无版本信息
```

---

## 步骤 2: 添加非 root 用户

创建 `Dockerfile.nonroot`：

```dockerfile
FROM python:3.12-slim

WORKDIR /app

# 安装依赖
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 创建非 root 用户
RUN groupadd -r appuser && useradd -r -g appuser -d /app -s /sbin/nologin appuser

# 复制应用代码
COPY . .

# 修改文件所有者
RUN chown -R appuser:appuser /app

# 切换到非 root 用户
USER appuser

EXPOSE 5000

CMD ["python", "app.py"]
```

构建并验证：

```bash
docker build -f Dockerfile.nonroot -t secure-app:nonroot .

# 验证用户
docker run --rm secure-app:nonroot whoami
# 输出: appuser

# 验证无法使用特权操作
docker run --rm secure-app:nonroot apt-get update
# 输出: 权限错误
```

---

## 步骤 3: 删除不必要的工具

创建 `Dockerfile.minimal`：

```dockerfile
FROM python:3.12-slim

WORKDIR /app

# 只安装必要的系统依赖（如果有）
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    curl \
    && rm -rf /var/lib/apt/lists/*

# 安装 Python 依赖
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 创建非 root 用户
RUN groupadd -r appuser && useradd -r -g appuser -d /app -s /sbin/nologin appuser

COPY . .

RUN chown -R appuser:appuser /app

USER appuser

EXPOSE 5000

CMD ["python", "app.py"]
```

构建并对比：

```bash
docker build -f Dockerfile.minimal -t secure-app:minimal .

# 对比镜像大小
docker images | grep -E "insecure-app|secure-app"
# insecure-app:latest     800MB
# secure-app:minimal      220MB
```

---

## 步骤 4: 添加 HEALTHCHECK

创建 `Dockerfile.healthcheck`：

```dockerfile
FROM python:3.12-slim

WORKDIR /app

RUN apt-get update && \
    apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

RUN groupadd -r appuser && useradd -r -g appuser -d /app -s /sbin/nologin appuser

COPY . .

RUN chown -R appuser:appuser /app

USER appuser

EXPOSE 5000

# 添加健康检查
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:5000/health || exit 1

CMD ["python", "app.py"]
```

构建并测试：

```bash
docker build -f Dockerfile.healthcheck -t secure-app:healthcheck .

# 运行容器
docker run -d --name health-test secure-app:healthcheck

# 等待几秒后检查健康状态
sleep 10
docker ps --filter name=health-test
# 应该看到 (healthy) 状态

# 查看健康检查详情
docker inspect --format='{{.State.Health.Status}}' health-test
# 输出: healthy

# 查看健康检查日志
docker inspect --format='{{json .State.Health}}' health-test | jq

docker stop health-test && docker rm health-test
```

---

## 步骤 5: 使用 Trivy 扫描漏洞

### 安装 Trivy

```bash
# 安装 Trivy
curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin

# 验证安装
trivy --version
```

### 扫描不安全的镜像

```bash
trivy image insecure-app:latest
```

输出示例：

```
insecure-app:latest (debian 12.2)

Total: 156 (UNKNOWN: 5, LOW: 89, MEDIUM: 42, HIGH: 18, CRITICAL: 2)
```

查看高危和严重漏洞：

```bash
trivy image --severity HIGH,CRITICAL insecure-app:latest
```

### 扫描优化后的镜像

```bash
trivy image secure-app:minimal
```

对比结果：

```bash
# 生成报告
trivy image --format json --output insecure-report.json insecure-app:latest
trivy image --format json --output secure-report.json secure-app:minimal

# 统计漏洞数量
jq '.Results[].Vulnerabilities | length' insecure-report.json
jq '.Results[].Vulnerabilities | length' secure-report.json
```

---

## 步骤 6: 创建最终安全版本

创建 `Dockerfile.secure`：

```dockerfile
# 使用固定的基础镜像版本
FROM python:3.12-slim-bookworm

# 设置元数据
LABEL maintainer="security@example.com"
LABEL version="1.0"
LABEL description="Secure Flask application"

WORKDIR /app

# 只安装必要的依赖，使用 --no-install-recommends
RUN apt-get update && \
    apt-get install -y --no-install-recommends curl && \
    rm -rf /var/lib/apt/lists/*

# 安装 Python 依赖
COPY requirements.txt .
RUN pip install --no-cache-dir --no-deps -r requirements.txt

# 创建非 root 用户
RUN groupadd -r appuser && \
    useradd -r -g appuser -d /app -s /sbin/nologin appuser

# 复制应用代码
COPY --chown=appuser:appuser . .

# 切换到非 root 用户
USER appuser

EXPOSE 5000

# 添加健康检查
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:5000/health || exit 1

CMD ["python", "app.py"]
```

构建最终安全版本：

```bash
docker build -f Dockerfile.secure -t secure-app:final .
```

---

## 步骤 7: 运行时安全加固

### 只读文件系统

```bash
docker run -d --name readonly-test --read-only --tmpfs /tmp secure-app:final

# 验证文件系统只读
docker exec readonly-test touch /test
# 输出: Read-only file system

docker stop readonly-test && docker rm readonly-test
```

### 删除所有 capabilities

```bash
docker run -d --name nocap-test \
    --cap-drop ALL \
    --cap-add NET_BIND_SERVICE \
    secure-app:final

# 验证 capabilities
docker exec nocap-test cat /proc/1/status | grep Cap
docker stop nocap-test && docker rm nocap-test
```

### 禁止提权

```bash
docker run -d --name nopriv-test \
    --security-opt no-new-privileges \
    secure-app:final

docker stop nopriv-test && docker rm nopriv-test
```

### 限制资源

```bash
docker run -d --name limited-test \
    --memory=256m \
    --cpus=0.5 \
    --pids-limit 100 \
    secure-app:final

docker stats limited-test --no-stream
docker stop limited-test && docker rm limited-test
```

---

## 步骤 8: 完整的安全启动脚本

创建 `run-secure.sh`：

```bash
#!/bin/bash

docker run -d \
    --name secure-app \
    --read-only \
    --tmpfs /tmp:noexec,nosuid,size=100m \
    --cap-drop ALL \
    --cap-add NET_BIND_SERVICE \
    --security-opt no-new-privileges \
    --memory=256m \
    --cpus=0.5 \
    --pids-limit 100 \
    -p 5000:5000 \
    secure-app:final

echo "Secure app started at http://localhost:5000"
echo "Health check: curl http://localhost:5000/health"
```

```bash
chmod +x run-secure.sh
./run-secure.sh
```

---

## 验证方法

### 1. 安全检查清单

```bash
# 检查是否以 root 运行
docker exec secure-app whoami
# 期望: appuser

# 检查健康状态
docker ps --filter name=secure-app
# 期望: (healthy)

# 检查镜像大小
docker images secure-app:final
# 期望: < 250MB

# 检查不必要的工具
docker exec secure-app which vim telnet nmap
# 期望: 无输出

# 检查漏洞
trivy image --severity HIGH,CRITICAL secure-app:final
# 期望: 0 个 CRITICAL，尽量少 HIGH
```

### 2. 功能测试

```bash
# 测试应用功能
curl http://localhost:5000/
curl http://localhost:5000/health

# 测试安全限制
docker exec secure-app touch /test
# 期望: Read-only file system 错误
```

### 3. 对比报告

创建对比表格：

| 安全特性 | insecure-app | secure-app |
|---------|--------------|------------|
| 基础镜像 | ubuntu:latest | python:3.12-slim-bookworm |
| 运行用户 | root | appuser |
| 镜像大小 | 800MB | 220MB |
| HEALTHCHECK | 无 | 有 |
| 不必要工具 | vim/telnet/nmap | 仅 curl |
| 高危漏洞 | 20+ | 0-2 |
| 只读文件系统 | 否 | 是 |
| Capabilities | 全部 | 最小化 |

---

## 思考题

1. **为什么不能以 root 用户运行容器？** 如果攻击者突破容器，会造成什么后果？

2. **删除不必要的工具（如 vim、telnet）如何提高安全性？** 这些工具如何被攻击者利用？

3. **HEALTHCHECK 的作用是什么？** 它与 Kubernetes 的 livenessProbe/readinessProbe 有什么关系？

4. **`--cap-drop ALL` 的含义是什么？** 为什么需要 `--cap-add NET_BIND_SERVICE`？

5. **只读文件系统（`--read-only`）如何防止攻击？** 如果应用需要写入文件怎么办？

6. **Trivy 扫描的漏洞来源有哪些？** 如何持续跟踪和修复新发现的漏洞？

---

## 清理步骤

```bash
# 停止并删除所有测试容器
docker rm -f $(docker ps -aq --filter ancestor=secure-app)
docker rm -f $(docker ps -aq --filter ancestor=insecure-app)

# 删除所有实验镜像
docker rmi insecure-app:latest
docker rmi secure-app:nonroot secure-app:minimal secure-app:healthcheck secure-app:final

# 删除报告文件
rm -f insecure-report.json secure-report.json

# 删除实验目录（可选）
cd ~ && rm -rf ~/docker-security-lab
```

---

## 进阶挑战

1. 使用 `docker-slim` 进一步压缩镜像并分析安全改进
2. 配置 CI/CD 流水线，在构建时自动运行 Trivy 扫描
3. 使用 `falco` 监控容器运行时安全事件
4. 实现镜像签名和验证（使用 `cosign`）
5. 配置 Rootless Docker 运行环境

```bash
# 安装 docker-slim
curl -sL https://raw.githubusercontent.com/docker-slim/docker-slim/master/scripts/install-dockerslim.sh | sudo -E bash -

# 分析并压缩
docker-slim build --http-probe-cmd http://localhost:5000/health secure-app:final
```
