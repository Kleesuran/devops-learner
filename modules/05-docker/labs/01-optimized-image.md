# Lab 01: 构建优化的 Docker 镜像

## 实验目标

完成本实验后，你将能够：
- 构建未优化的 Docker 镜像并分析其问题
- 使用多阶段构建（multi-stage build）优化镜像
- 利用层缓存（layer caching）减少构建时间
- 选择合适的基础镜像（slim/alpine）减小镜像体积
- 对比优化前后的镜像大小和构建时间

## 前置条件

- 已安装 Docker（参考 Module 05 README）
- 了解 Dockerfile 基本指令（FROM、RUN、COPY、CMD）
- 了解 Python 或 Go 基础知识

## 实验环境准备

创建实验目录：

```bash
mkdir -p ~/docker-image-lab && cd ~/docker-image-lab
```

### 准备 Python Flask 应用

创建 `app.py`：

```python
from flask import Flask
import os

app = Flask(__name__)

@app.route('/')
def hello():
    return "Hello from optimized Docker image!"

@app.route('/health')
def health():
    return {"status": "healthy"}, 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
```

创建 `requirements.txt`：

```
Flask==3.0.0
requests==2.31.0
numpy==1.26.2
pandas==2.1.4
```

---

## 步骤 1: 构建未优化的镜像

创建 `Dockerfile.unoptimized`：

```dockerfile
# 未优化的 Dockerfile
FROM python:3.12

WORKDIR /app

# 问题 1: 一次性复制所有文件，任何修改都会触发依赖重新安装
COPY . .

# 问题 2: 没有使用 --no-cache-dir，pip 缓存会增大镜像
RUN pip install -r requirements.txt

# 问题 3: 使用完整的基础镜像（约 1GB）
# 问题 4: 没有 .dockerignore，会复制不必要的文件

EXPOSE 5000

CMD ["python", "app.py"]
```

创建 `.dockerignore.unoptimized`（空文件或不存在）：

```bash
touch .dockerignore.unoptimized
```

构建未优化的镜像：

```bash
docker build -f Dockerfile.unoptimized -t flask-app:unoptimized .
```

记录镜像大小：

```bash
docker images flask-app:unoptimized
# 输出示例：约 1.05GB
```

**问题分析**：
1. 基础镜像 `python:3.12` 约 1GB，包含大量不必要的工具
2. 没有利用层缓存，任何代码修改都会重新安装依赖
3. pip 缓存被保留在镜像中
4. 没有 `.dockerignore`，可能复制 `.git`、`__pycache__` 等

---

## 步骤 2: 优化基础镜像

创建 `Dockerfile.slim`：

```dockerfile
# 使用 slim 版本（约 150MB vs 1GB）
FROM python:3.12-slim

WORKDIR /app

# 先复制依赖文件，利用层缓存
COPY requirements.txt .

# 使用 --no-cache-dir 避免缓存
RUN pip install --no-cache-dir -r requirements.txt

# 再复制应用代码
COPY . .

EXPOSE 5000

CMD ["python", "app.py"]
```

创建 `.dockerignore`：

```
.git
__pycache__
*.pyc
*.pyo
.env
.venv
*.md
.pytest_cache
.mypy_cache
```

构建优化后的镜像：

```bash
docker build -f Dockerfile.slim -t flask-app:slim .
```

对比镜像大小：

```bash
docker images flask-app
# 输出示例：
# flask-app   unoptimized   1.05GB
# flask-app   slim          245MB
```

**优化效果**：镜像大小从 1.05GB 降到 245MB（减少 77%）

---

## 步骤 3: 层缓存优化验证

修改 `app.py`（添加一个路由）：

```python
@app.route('/test')
def test():
    return "Test route"
```

重新构建两个版本，观察构建时间：

```bash
# 未优化版本
time docker build -f Dockerfile.unoptimized -t flask-app:unoptimized-v2 .

# 优化版本
time docker build -f Dockerfile.slim -t flask-app:slim-v2 .
```

**观察结果**：
- 未优化版本：每次都要重新安装依赖（约 30 秒）
- 优化版本：依赖层使用缓存，只重新构建代码层（约 2 秒）

查看镜像层：

```bash
docker history flask-app:slim-v2
```

---

## 步骤 4: 多阶段构建（Go 应用）

创建 Go 应用 `main.go`：

```go
package main

import (
    "fmt"
    "net/http"
)

func main() {
    http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
        fmt.Fprintf(w, "Hello from Go!")
    })

    http.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
        w.WriteHeader(http.StatusOK)
        fmt.Fprintf(w, "OK")
    })

    fmt.Println("Server starting on :8080")
    http.ListenAndServe(":8080", nil)
}
```

创建 `go.mod`：

```bash
go mod init goapp
```

### 未优化的 Go Dockerfile

创建 `Dockerfile.go-unoptimized`：

```dockerfile
FROM golang:1.22

WORKDIR /app

COPY . .

RUN go build -o server

EXPOSE 8080

CMD ["./server"]
```

构建：

```bash
docker build -f Dockerfile.go-unoptimized -t goapp:unoptimized .
docker images goapp:unoptimized
# 输出示例：约 950MB
```

### 多阶段构建优化

创建 `Dockerfile.go-optimized`：

```dockerfile
# 构建阶段
FROM golang:1.22 AS builder

WORKDIR /build

# 先复制依赖文件
COPY go.mod .
RUN go mod download

# 再复制源码
COPY . .

# 静态编译，减小体积
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o server

# 运行阶段
FROM alpine:3.19

# 安装必要的 CA 证书
RUN apk --no-cache add ca-certificates

WORKDIR /app

# 只从构建阶段复制编译好的二进制文件
COPY --from=builder /build/server .

EXPOSE 8080

CMD ["./server"]
```

构建优化版本：

```bash
docker build -f Dockerfile.go-optimized -t goapp:optimized .
```

对比结果：

```bash
docker images goapp
# 输出示例：
# goapp   unoptimized   950MB
# goapp   optimized     12MB
```

**优化效果**：镜像大小从 950MB 降到 12MB（减少 99%）

---

## 步骤 5: 使用 BuildKit 进一步优化

启用 BuildKit：

```bash
export DOCKER_BUILDKIT=1
```

创建 `Dockerfile.buildkit`：

```dockerfile
# syntax=docker/dockerfile:1

FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .

# 使用 BuildKit 缓存挂载，跨构建共享 pip 缓存
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install -r requirements.txt

COPY . .

EXPOSE 5000

CMD ["python", "app.py"]
```

构建：

```bash
docker build -f Dockerfile.buildkit -t flask-app:buildkit .
```

---

## 验证方法

### 1. 对比所有镜像大小

```bash
docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}" | grep -E "flask-app|goapp"
```

预期结果：
- Python 未优化：~1GB
- Python slim：~245MB
- Python buildkit：~245MB
- Go 未优化：~950MB
- Go 优化：~12MB

### 2. 测试应用运行

```bash
# 测试 Python 应用
docker run -d -p 5000:5000 --name flask-test flask-app:slim
curl http://localhost:5000/
curl http://localhost:5000/health
docker stop flask-test && docker rm flask-test

# 测试 Go 应用
docker run -d -p 8080:8080 --name go-test goapp:optimized
curl http://localhost:8080/
curl http://localhost:8080/health
docker stop go-test && docker rm go-test
```

### 3. 验证层缓存

修改 `app.py` 后重新构建，观察构建日志：

```bash
docker build -f Dockerfile.slim -t flask-app:slim-test .
```

应该看到类似输出：

```
Step 4/7 : COPY requirements.txt .
 ---> Using cache          # 使用缓存
Step 5/7 : RUN pip install --no-cache-dir -r requirements.txt
 ---> Using cache          # 使用缓存
Step 6/7 : COPY . .
 ---> abc123def456         # 重新构建
```

### 4. 查看镜像层详情

```bash
docker history flask-app:slim
docker history goapp:optimized
```

---

## 思考题

1. **为什么多阶段构建能大幅减小镜像大小？** 最终镜像中包含了哪些内容？

2. **层缓存优化的关键是什么？** 为什么要先 `COPY requirements.txt` 再 `COPY .`？

3. **slim 和 alpine 基础镜像有什么区别？** 各有什么优缺点？在什么场景下选择哪个？

4. **BuildKit 的 `--mount=type=cache` 有什么好处？** 它与传统的 pip 缓存有什么区别？

5. **在生产环境中，除了镜像大小，还需要考虑哪些优化因素？**（提示：安全性、可追溯性、构建速度）

---

## 清理步骤

```bash
# 停止并删除所有测试容器
docker rm -f $(docker ps -aq --filter ancestor=flask-app)
docker rm -f $(docker ps -aq --filter ancestor=goapp)

# 删除所有实验镜像
docker rmi flask-app:unoptimized flask-app:slim flask-app:slim-v2 flask-app:buildkit
docker rmi goapp:unoptimized goapp:optimized

# 删除实验目录（可选）
cd ~ && rm -rf ~/docker-image-lab
```

---

## 进阶挑战

1. 尝试将 Python 应用打包为 alpine 版本，解决可能出现的兼容性问题
2. 使用 `docker-slim` 工具进一步压缩镜像
3. 配置 GitHub Actions 自动构建并推送优化后的镜像
4. 使用 `dive` 工具分析镜像层，找出可以优化的地方

```bash
# 安装 dive
wget https://github.com/wagoodman/dive/releases/latest/download/dive_0.12.0_linux_amd64.deb
sudo dpkg -i dive_*.deb

# 分析镜像
dive flask-app:slim
```
