# Module 05: Docker 容器化

> 预计学习时间：7 天

## 学习目标

完成本模块后，你将能够：
- 理解容器底层技术（Namespace、Cgroups、Union FS）
- 编写高质量的 Dockerfile（多阶段构建、层缓存优化）
- 管理容器网络和存储
- 实施容器安全最佳实践
- 使用阿里云 ACR 管理镜像
- 调试和优化容器应用

---

## 1. 容器本质

### 1.1 三大底层技术

```
容器 = Namespace（隔离） + Cgroups（限制） + Union FS（文件系统）

┌─────────────────────────────────────────┐
│              容器 A                      │
│  Namespace: 独立的 PID/NET/MNT/USER     │
│  Cgroups: 限制 CPU 50%, 内存 256MB      │
│  Union FS: 只读镜像层 + 可写容器层       │
└─────────────────────────────────────────┘
```

**Namespace** — 隔离：
- PID：独立的进程 ID 空间
- NET：独立的网络栈（IP、端口、路由表）
- MNT：独立的文件系统挂载点
- USER：独立的用户和组 ID
- UTS：独立的主机名
- IPC：独立的进程间通信

**Cgroups** — 限制：
```bash
# 查看容器的 cgroup 限制
docker inspect <container> | grep -i cgroup

# 运行时限制
docker run --memory=256m --cpus=0.5 myapp
```

**Union FS（联合文件系统）**：
```
镜像层（只读）：
  Layer 4: CMD ["python", "app.py"]
  Layer 3: COPY app.py /app/
  Layer 2: RUN pip install flask
  Layer 1: RUN apt-get install python3
  Layer 0: Ubuntu Base

容器层（可写，Copy-on-Write）：
  运行时产生的文件变更
```

### 1.2 容器 vs 虚拟机

```
┌─── 虚拟机架构 ──────────────────┐    ┌─── 容器架构 ──────────────────┐
│  App A │  App B │  App C       │    │  App A │  App B │  App C       │
│  Bins/ │  Bins/ │  Bins/       │    │  Bins/ │  Bins/ │  Bins/       │
│  Libs  │  Libs  │  Libs        │    │  Bins  │  Bins  │  Bins        │
│  Guest │  Guest │  Guest       │    ├────────┴────────┴──────────────┤
│   OS   │   OS   │   OS         │    │         Docker Engine          │
│  Hypervisor (VMware/KVM)       │    │         Host OS (可选)          │
│         Hardware               │    │         Hardware               │
└────────────────────────────────┘    └────────────────────────────────┘

虚拟机：完整 OS + 应用，启动慢（分钟级），占用大（GB 级）
容器：共享宿主机内核，启动快（秒级），占用小（MB 级）
```

| 特性 | 虚拟机 | 容器 |
|------|--------|------|
| 启动速度 | 分钟级 | 秒级 |
| 磁盘占用 | GB 级 | MB 级 |
| 性能开销 | 较大（完整 OS） | 极小（共享内核） |
| 隔离性 | 强（硬件级） | 较弱（进程级） |
| 密度 | 低（一台宿主机几十个） | 高（一台宿主机数百个） |
| 适用场景 | 需要强隔离、不同 OS | 微服务、快速部署 |

---

## 2. Docker 安装与配置

### 2.1 安装 Docker

```bash
# Ubuntu/Debian
sudo apt-get update
sudo apt-get install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Alibaba Cloud Linux / CentOS
sudo yum install -y yum-utils
sudo yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo
sudo yum install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker

# 验证安装
docker --version
docker run hello-world
```

### 2.2 Docker Daemon 配置

```json
// /etc/docker/daemon.json
{
  "registry-mirrors": [
    "https://registry.cn-hangzhou.aliyuncs.com"
  ],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "storage-driver": "overlay2",
  "default-address-pools": [
    {
      "base": "172.80.0.0/16",
      "size": 24
    }
  ],
  "live-restore": true,
  "userland-proxy": false
}
```

```bash
# 配置后重启 Docker
sudo systemctl restart docker

# 关键配置说明：
# registry-mirrors: 镜像加速器（国内必配）
# log-driver/log-opts: 限制容器日志大小，防止磁盘撑满
# storage-driver: overlay2 是推荐的存储驱动
# live-restore: Docker daemon 重启后容器不中断
```

### 2.3 非 root 用户使用 Docker

```bash
# 将当前用户加入 docker 组
sudo usermod -aG docker $USER
newgrp docker

# 验证
docker ps
```

---

## 3. Dockerfile 最佳实践

### 3.1 完整 Dockerfile 指令参考

```dockerfile
# === 构建指令 ===

# FROM: 基础镜像（每个 Dockerfile 必须以此开头）
FROM python:3.12-slim              # 推荐 slim/alpine 变体
FROM node:20.11-alpine AS builder  # 命名构建阶段
FROM scratch                       # 空镜像（Go 静态编译常用）

# RUN: 构建时执行命令（每条 RUN 创建一层）
RUN apt-get update && apt-get install -y --no-install-recommends curl
RUN pip install --no-cache-dir flask

# COPY: 复制文件到镜像
COPY requirements.txt /app/        # 复制单个文件
COPY . /app/                       # 复制整个目录
COPY --from=builder /build/app /usr/local/bin/  # 从其他阶段复制

# ADD: 类似 COPY，但支持自动解压 tar 和远程 URL（不推荐）
ADD app.tar.gz /opt/               # 会自动解压

# WORKDIR: 设置工作目录（后续指令在此目录执行）
WORKDIR /app

# ARG: 构建时变量（仅在构建阶段可用）
ARG VERSION=1.0
RUN echo "Building version $VERSION"

# === 运行指令 ===

# ENV: 运行时环境变量
ENV APP_ENV=production
ENV DATABASE_URL=postgresql://localhost/mydb

# EXPOSE: 声明容器监听的端口（仅作文档，实际映射靠 -p）
EXPOSE 8080

# VOLUME: 声明匿名卷
VOLUME ["/data", "/logs"]

# USER: 切换运行用户
USER appuser

# HEALTHCHECK: 健康检查
HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

# CMD: 容器启动时的默认命令（可被 docker run 参数覆盖）
CMD ["python", "app.py"]

# ENTRYPOINT: 容器启动命令（不可被覆盖，除非用 --entrypoint）
ENTRYPOINT ["python", "app.py"]
```

### 3.2 CMD vs ENTRYPOINT

```dockerfile
# CMD: 用户可覆盖
CMD ["python", "app.py"]
# docker run myapp              → python app.py
# docker run myapp bash         → bash

# ENTRYPOINT: 固定入口，CMD 作为默认参数
ENTRYPOINT ["python"]
CMD ["app.py"]
# docker run myapp              → python app.py
# docker run myapp script.py    → python script.py

# 最佳实践：ENTRYPOINT 定义入口程序，CMD 提供默认参数
ENTRYPOINT ["gunicorn"]
CMD ["-b", "0.0.0.0:8080", "app:create_app()"]
```

### 3.3 基础示例

```dockerfile
# 一个简单的 Python Web 应用
FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

EXPOSE 8000

CMD ["python", "app.py"]
```

### 3.4 多阶段构建

```dockerfile
# ============ 构建阶段 ============
FROM golang:1.22 AS builder

WORKDIR /build
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /app ./cmd/server

# ============ 运行阶段 ============
FROM alpine:3.19

RUN apk --no-cache add ca-certificates tzdata
COPY --from=builder /app /usr/local/bin/app

# 非 root 用户
RUN adduser -D -u 1000 appuser
USER appuser

EXPOSE 8080
ENTRYPOINT ["app"]
```

**多阶段构建的优势**：
- 最终镜像不包含编译工具链和源码
- 镜像大小从 ~1GB 降到 ~15MB
- 减少攻击面

**更多多阶段构建示例**：

```dockerfile
# Node.js 前端应用
# === 构建阶段 ===
FROM node:20-alpine AS builder
WORKDIR /build
COPY package.json pnpm-lock.yaml ./
RUN corepack enable && pnpm install --frozen-lockfile
COPY . .
RUN pnpm build

# === 运行阶段 ===
FROM nginx:1.25-alpine
COPY --from=builder /build/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
```

```dockerfile
# Java Spring Boot
# === 构建阶段 ===
FROM maven:3.9-eclipse-temurin-21 AS builder
WORKDIR /build
COPY pom.xml .
RUN mvn dependency:go-offline
COPY src ./src
RUN mvn package -DskipTests

# === 运行阶段 ===
FROM eclipse-temurin:21-jre-alpine
RUN adduser -D -u 1000 appuser
USER appuser
COPY --from=builder /build/target/*.jar /app/app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
```

### 3.5 层缓存优化

```dockerfile
# 差的写法 — 任何文件变更都导致依赖重新安装
COPY . .
RUN pip install -r requirements.txt

# 好的写法 — 先复制依赖文件，利用缓存
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
```

**缓存原理**：Docker 按 Dockerfile 中的指令顺序构建，每层都有缓存。只要某一层的输入没变，就直接使用缓存。

**缓存失效规则**：
- `COPY` 或 `ADD` 指令：源文件内容变化 → 缓存失效
- `RUN` 指令：指令文本变化 → 缓存失效
- 某层缓存失效 → 后续所有层都重新构建

### 3.6 .dockerignore

```
.git
.env
*.md
__pycache__
node_modules
.dockerignore
Dockerfile
docker-compose*.yml
.github/
tests/
```

### 3.7 安全最佳实践

```dockerfile
# 1. 使用最小基础镜像
FROM python:3.12-slim          # 比 python:3.12 小很多
# FROM alpine:3.19             # 更小，但注意 musl vs glibc 兼容性

# 2. 固定版本（不要用 latest）
FROM node:20.11-alpine          # 明确版本

# 3. 不以 root 运行
RUN addgroup -S app && adduser -S app -G app
USER app

# 4. 使用 HEALTHCHECK
HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

# 5. 不安装不必要的包
# 避免: RUN apt-get install -y vim wget curl telnet

# 6. 合并 RUN 指令减少层数
RUN apt-get update && \
    apt-get install -y --no-install-recommends curl && \
    rm -rf /var/lib/apt/lists/*

# 7. 使用 COPY 而非 ADD（ADD 有额外的 tar 解压和 URL 下载功能，容易引入风险）
COPY app.conf /etc/app/         # 好
# ADD app.conf /etc/app/        # 不推荐

# 8. 使用 .dockerignore 排除敏感文件
# .dockerignore 中必须包含 .env, *.pem, *.key 等

# 9. 不泄露构建参数
ARG SECRET_KEY                  # ARG 只在构建时可用，不会出现在最终镜像
RUN echo "building..."
# 不要用 ENV 传递敏感信息
```

---

## 4. 容器生命周期

### 4.1 状态转换

```
Created → Running → Paused → Running
                ↘ Exited → Running (restart)
                ↘ Dead (不可恢复)
```

```bash
# 创建容器（不启动）
docker create --name myapp myapp:v1

# 启动已创建的容器
docker start myapp

# 运行新容器（创建 + 启动）
docker run -d --name myapp myapp:v1

# 暂停容器（发送 SIGSTOP）
docker pause myapp

# 恢复容器（发送 SIGCONT）
docker unpause myapp

# 停止容器（先 SIGTERM，等待 10s 后 SIGKILL）
docker stop myapp

# 停止容器（自定义等待时间）
docker stop -t 30 myapp

# 重启容器
docker restart myapp

# 杀死容器（直接 SIGKILL）
docker kill myapp

# 删除容器
docker rm myapp
docker rm -f myapp          # 强制删除运行中的容器
```

### 4.2 容器退出码

```bash
docker inspect --format='{{.State.ExitCode}}' myapp

# 常见退出码：
# 0   — 正常退出
# 1   — 应用错误
# 137 — 被 SIGKILL（OOM 或 docker kill）
# 139 — 被 SIGSEGV（段错误）
# 143 — 被 SIGTERM（docker stop）
# 127 — 命令不存在
# 126 — 命令不可执行
```

### 4.3 重启策略

```bash
docker run -d --restart unless-stopped myapp

# 重启策略：
# no            — 不自动重启（默认）
# on-failure    — 非 0 退出时重启
# always        — 总是重启（包括手动 stop 后 Docker 重启时）
# unless-stopped — 类似 always，但手动 stop 后不再自动重启
```

---

## 5. 容器网络

### 5.1 网络模式

```bash
# bridge（默认）— 容器有独立 IP，通过 docker0 网桥与宿主机通信
docker run --network bridge myapp
docker run myapp                            # 同上

# host — 容器直接使用宿主机网络（无隔离）
docker run --network host myapp

# none — 无网络（完全隔离）
docker run --network none myapp

# container — 共享另一个容器的网络命名空间
docker run --network container:web myapp
```

```
┌─── bridge 模式 ──────────────────────────────────────────┐
│                                                           │
│  Host                                                     │
│  ┌─────────────────────────────────────────────┐         │
│  │  docker0 (172.17.0.1)                       │         │
│  │    │                                         │         │
│  │    ├── container A (172.17.0.2:8080)        │         │
│  │    │     ↕ -p 80:8080                       │         │
│  │    │                                         │         │
│  │    ├── container B (172.17.0.3:8080)        │         │
│  │    │     ↕ -p 81:8080                       │         │
│  │    │                                         │         │
│  │  Host Port 80, 81                            │         │
│  └─────────────────────────────────────────────┘         │
└───────────────────────────────────────────────────────────┘
```

### 5.2 自定义网络

```bash
# 创建自定义网络
docker network create --driver bridge mynet

# 容器加入网络
docker run --network mynet --name web nginx
docker run --network mynet --name api python:app

# 同一网络中的容器可以通过容器名互相访问（内置 DNS）
# api 容器中可以: curl http://web:80

# 查看网络详情
docker network inspect mynet

# 将运行中的容器加入网络
docker network connect mynet running-container

# 断开网络
docker network disconnect mynet running-container
```

### 5.3 网络排查

```bash
# 查看容器的 IP 地址
docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' web

# 查看端口映射
docker port web

# 查看网络列表
docker network ls

# 进入容器的网络命名空间（高级调试）
PID=$(docker inspect -f '{{.State.Pid}}' web)
nsenter -t $PID -n ss -tlnp
```

---

## 6. 容器存储

```bash
# Volume（推荐）— 由 Docker 管理
docker volume create mydata
docker run -v mydata:/var/lib/mysql mysql

# Bind Mount — 直接映射宿主机路径
docker run -v /host/path:/container/path myapp

# tmpfs — 仅存在于内存（临时数据）
docker run --tmpfs /tmp myapp
```

**Volume vs Bind Mount**：

| 特性 | Volume | Bind Mount |
|------|--------|------------|
| 管理方式 | Docker 管理 | 宿主机路径 |
| 可移植性 | 高（跨平台） | 低（依赖宿主机路径） |
| 性能 | 好 | 更好（直接访问文件系统） |
| 适用场景 | 数据库、持久数据 | 开发时挂载源码 |

```bash
# Volume 管理
docker volume ls                          # 列出所有 volume
docker volume inspect mydata              # 查看详情
docker volume prune                       # 删除未使用的 volume
docker volume rm mydata                   # 删除指定 volume
```

---

## 7. 镜像管理

### 7.1 镜像标签策略

```bash
# 标签命名规范
# registry/namespace/repository:tag

# 好的标签实践
myapp:1.0.0                          # 语义化版本
myapp:1.0.0-alpine                   # 带基础镜像标识
myapp:20240115-abc1234               # 日期 + Git SHA
registry.cn-hangzhou.aliyuncs.com/ns/myapp:v1.2.3  # 完整路径

# 避免的标签
myapp:latest                         # 不可追溯，生产环境禁用
myapp:dev                            # 含义模糊
```

### 7.2 镜像构建与分发

```bash
# 构建
docker build -t myapp:v1.0.0 .
docker build -t myapp:v1.0.0 --build-arg VERSION=1.0.0 .

# 打标签
docker tag myapp:v1.0.0 registry.cn-hangzhou.aliyuncs.com/my-ns/myapp:v1.0.0

# 推送
docker push registry.cn-hangzhou.aliyuncs.com/my-ns/myapp:v1.0.0

# 查看镜像层
docker history myapp:v1.0.0

# 查看镜像大小
docker images myapp

# 删除镜像
docker rmi myapp:v1.0.0
```

### 7.3 BuildKit 高级特性

```bash
# 启用 BuildKit
export DOCKER_BUILDKIT=1

# 或使用 buildx
docker buildx build -t myapp:v1 .
```

```dockerfile
# syntax=docker/dockerfile:1

# BuildKit: 挂载缓存（跨构建共享）
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install -r requirements.txt

# BuildKit: 挂载 secret（不在镜像中留下密钥）
RUN --mount=type=secret,id=npm_token \
    NPM_TOKEN=$(cat /run/secrets/npm_token) npm install

# BuildKit: 挂载 SSH（用于 clone 私有仓库）
RUN --mount=type=ssh \
    git clone git@github.com:org/private-repo.git
```

```bash
# 使用 secret 构建
docker build --secret id=npm_token,src=.npm_token .

# 使用 SSH 构建
docker build --ssh default .
```

---

## 8. 调试与排查

### 8.1 容器调试

```bash
# 查看容器日志
docker logs -f myapp                    # 实时跟踪
docker logs --tail 100 myapp            # 最后 100 行
docker logs --since 1h myapp            # 最近 1 小时
docker logs --since "2024-01-15" myapp  # 指定时间

# 进入运行中的容器
docker exec -it myapp sh                # 用 sh（alpine 无 bash）
docker exec -it myapp bash              # 用 bash
docker exec myapp cat /etc/os-release   # 执行单个命令

# 容器内没有 shell 时的调试
docker cp myapp:/etc/app/config.yaml ./config.yaml  # 复制文件出来

# 查看容器资源使用
docker stats                            # 所有容器
docker stats myapp                      # 指定容器

# 查看容器详细信息
docker inspect myapp

# 查看容器进程
docker top myapp

# 查看容器文件系统变更
docker diff myapp
```

### 8.2 常见问题排查

```bash
# 容器启动后立即退出
docker logs myapp                       # 查看错误日志
docker inspect myapp                    # 查看 ExitCode

# 端口冲突
docker ps                               # 查看端口映射
ss -tlnp | grep 8080                    # 检查宿主机端口占用

# 网络连接问题
docker network inspect bridge           # 查看网络配置
docker exec myapp ping 8.8.8.8         # 测试外网连通性
docker exec myapp nslookup google.com   # 测试 DNS

# 磁盘空间不足
docker system df                        # 查看 Docker 磁盘使用
docker system prune -a                  # 清理未使用的资源
docker volume prune                     # 清理未使用的 volume

# OOM（内存不足）
docker inspect myapp                    # 查看 OOMKilled 字段
# 解决：增加内存限制或优化应用
docker run --memory=512m myapp
```

### 8.3 多阶段构建调试

```dockerfile
# 在构建阶段调试：使用 --mount=type=cache 和 RUN 输出
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install -r requirements.txt && \
    echo "Installed packages:" && pip list

# 构建时查看中间结果
docker build --progress=plain -t myapp .
```

---

## 9. 容器安全

### 9.1 运行时安全

```bash
# 只读文件系统
docker run --read-only --tmpfs /tmp myapp

# 删除所有 Linux capabilities
docker run --cap-drop ALL myapp

# 仅添加必要的 capabilities
docker run --cap-drop ALL --cap-add NET_BIND_SERVICE myapp

# 禁止提权
docker run --security-opt no-new-privileges myapp

# 限制 PID 数量（防止 fork bomb）
docker run --pids-limit 100 myapp
```

### 9.2 镜像安全扫描

```bash
# 使用 Trivy 扫描镜像
# 安装
curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin

# 扫描
trivy image myapp:v1
trivy image --severity HIGH,CRITICAL myapp:v1

# 扫描文件系统
trivy fs --scanners vuln .

# ACR 自动扫描
# 在 ACR 控制台启用「镜像安全扫描」
# 推送镜像后自动触发扫描
# 查看扫描结果，修复高危漏洞
```

### 9.3 Rootless Docker

```bash
# 安装 rootless Docker
dockerd-rootless-setuptool.sh install

# 使用 rootless Docker
export DOCKER_HOST=unix:///run/user/$(id -u)/docker.sock

# 验证
docker info | grep "Rootless"
# 应该显示: Rootless: true
```

---

## 10. 阿里云 ACR

### 10.1 基本操作

```bash
# 登录 ACR
docker login --username=<your-username> registry.cn-hangzhou.aliyuncs.com

# 构建镜像
docker build -t myapp:v1 .

# 打标签
docker tag myapp:v1 registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1

# 推送
docker push registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1

# 拉取
docker pull registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1
```

### 10.2 ACR 个人版 vs 企业版

| 特性 | 个人版（免费） | 企业版 |
|------|----------------|--------|
| 命名空间 | 1 个 | 多个 |
| 仓库数量 | 有限 | 不限 |
| 网络 | 公网 | 公网 + VPC |
| 安全扫描 | 基础 | 高级（Trivy） |
| P2P 加速 | 无 | 支持 |
| 适用场景 | 学习/个人项目 | 团队/生产环境 |

### 10.3 镜像生命周期管理

```bash
# 使用 aliyun CLI 管理 ACR
# 列出镜像仓库
aliyun cr GetRepoList --repoNamespace my-namespace

# 列出镜像标签
aliyun cr GetRepoTags --repoNamespace my-namespace --repoName myapp

# 配置生命周期策略（自动清理旧镜像）
# ACR 控制台 → 镜像仓库 → 镜像版本管理 → 版本清理规则
# 例如：保留最近 10 个版本，清理 30 天前的镜像
```

---

## 11. 常用命令速查

```bash
# 镜像操作
docker build -t myapp:v1 .                # 构建
docker images                              # 列出镜像
docker tag myapp:v1 registry/app:v1        # 打标签
docker push registry/app:v1                # 推送
docker pull registry/app:v1                # 拉取
docker rmi myapp:v1                        # 删除镜像
docker history myapp:v1                    # 查看镜像层

# 容器操作
docker run -d -p 80:8080 --name web myapp  # 后台运行
docker run -it myapp bash                  # 交互式运行
docker run --rm myapp echo hello           # 运行后自动删除
docker ps                                  # 查看运行中
docker ps -a                               # 查看所有（含已停止）
docker stop web                            # 停止
docker start web                           # 启动
docker rm web                              # 删除容器
docker logs -f web                         # 查看日志
docker exec -it web bash                   # 进入容器
docker inspect web                         # 查看详情
docker stats web                           # 资源使用
docker cp web:/path/file ./local           # 从容器复制文件
docker cp ./local web:/path/               # 复制到容器

# 清理
docker system prune -a                     # 清理所有未使用的资源
docker system prune -a --volumes           # 同时清理 volumes
docker volume prune                        # 清理未使用的 volume
docker network prune                       # 清理未使用的网络
```

---

## 12. 动手实验

### Lab 1: 构建优化的 Docker 镜像

将一个 Python Web 应用打包，使用多阶段构建，对比优化前后的镜像大小。

详见 [labs/01-optimized-image.md](labs/01-optimized-image.md)

### Lab 2: 容器安全加固

对一个现有镜像进行安全加固：非 root 运行、删除不必要工具、Trivy 扫描。

详见 [labs/02-security-hardening.md](labs/02-security-hardening.md)

### Cloud Lab: ACR 镜像管理

推送镜像到 ACR，配置自动安全扫描和生命周期策略。

详见 [cloud-lab/acr-management.md](cloud-lab/acr-management.md)

---

## 下一步

- 自测清单 → [checkpoint.md](checkpoint.md)
- 下一模块 → [Module 06: Docker Compose](../06-docker-compose/)
