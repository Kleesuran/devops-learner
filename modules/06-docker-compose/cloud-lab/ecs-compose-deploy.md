# Cloud Lab: ECS 上部署 Compose 应用

## 实验目标

完成本实验后，你将能够：
- 在阿里云 ECS 上安装和配置 Docker 环境
- 部署 Docker Compose 应用到 ECS
- 配置 Nginx 反向代理
- 使用 Let's Encrypt 配置 SSL 证书
- 实现自动续期
- 配置防火墙和安全组

## 前置条件

- 阿里云账号（已完成实名认证）
- 已购买 ECS 实例（推荐配置：2vCPU 4GB，Ubuntu 22.04）
- 已购买域名并完成备案（如果使用国内地域）
- 了解 Docker 和 Docker Compose 基础
- 了解 Linux 基础命令

## 费用说明

本实验涉及以下费用：
- ECS 实例：按量付费约 0.5-1 元/小时，包月约 100-200 元/月
- 域名（可选）：约 50-100 元/年
- SSL 证书：Let's Encrypt 免费
- 本实验预计费用：10-20 元（2-3 小时实验）

---

## 步骤 1: 准备 ECS 实例

### 1.1 创建 ECS 实例

1. 登录阿里云控制台
2. 进入 ECS 控制台：https://ecs.console.aliyun.com/
3. 点击「创建实例」
4. 配置：
   - 地域：选择离你最近的地域（如华东1-杭州）
   - 实例规格：ecs.t6-c1m2.large（2vCPU 4GB）或更高
   - 镜像：Ubuntu 22.04 64位
   - 存储：40GB ESSD 云盘
   - 网络：选择 VPC，分配公网 IP（带宽 1-5Mbps）
   - 安全组：开放 22（SSH）、80（HTTP）、443（HTTPS）端口
5. 设置登录密码或 SSH 密钥
6. 确认订单并创建

### 1.2 配置安全组

1. 在 ECS 控制台，找到实例
2. 点击「安全组」标签
3. 点击安全组 ID 进入详情
4. 点击「手动添加」入方向规则：
   - 授权策略：允许
   - 优先级：1
   - 协议类型：自定义 TCP
   - 端口范围：22/22
   - 授权对象：0.0.0.0/0（或你的 IP）
   - 描述：SSH
5. 添加 80 端口（HTTP）
6. 添加 443 端口（HTTPS）

### 1.3 连接 ECS

```bash
# 使用 SSH 连接
ssh root@<ECS公网IP>

# 或使用阿里云 Workbench
# 在 ECS 控制台点击「远程连接」→「Workbench」
```

---

## 步骤 2: 安装 Docker 环境

### 2.1 更新系统

```bash
sudo apt-get update
sudo apt-get upgrade -y
```

### 2.2 安装 Docker

```bash
# 安装依赖
sudo apt-get install -y ca-certificates curl gnupg lsb-release

# 添加 Docker 官方 GPG 密钥
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

# 配置 Docker 仓库
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# 安装 Docker
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动 Docker
sudo systemctl enable docker
sudo systemctl start docker

# 验证安装
docker --version
docker compose version
```

### 2.3 配置 Docker（可选）

```bash
# 配置镜像加速器（国内推荐）
sudo tee /etc/docker/daemon.json <<-'EOF'
{
  "registry-mirrors": [
    "https://registry.cn-hangzhou.aliyuncs.com"
  ],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF

# 重启 Docker
sudo systemctl daemon-reload
sudo systemctl restart docker
```

---

## 步骤 3: 准备应用代码

### 3.1 创建项目目录

```bash
mkdir -p ~/compose-deploy-lab && cd ~/compose-deploy-lab
```

### 3.2 创建 Flask 应用

创建 `app.py`：

```python
from flask import Flask, jsonify
import os
from datetime import datetime

app = Flask(__name__)

@app.route('/')
def home():
    return jsonify({
        "message": "Hello from ECS deployed app!",
        "hostname": os.getenv('HOSTNAME'),
        "environment": os.getenv('APP_ENV', 'production'),
        "timestamp": datetime.now().isoformat()
    })

@app.route('/health')
def health():
    return jsonify({"status": "healthy"}), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
```

创建 `requirements.txt`：

```
Flask==3.0.0
gunicorn==21.2.0
```

### 3.3 创建 Dockerfile

创建 `Dockerfile`：

```dockerfile
FROM python:3.12-slim

WORKDIR /app

# 安装系统依赖
RUN apt-get update && \
    apt-get install -y --no-install-recommends curl && \
    rm -rf /var/lib/apt/lists/*

# 安装 Python 依赖
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 复制应用代码
COPY . .

# 创建非 root 用户
RUN groupadd -r appuser && useradd -r -g appuser -d /app -s /sbin/nologin appuser && \
    chown -R appuser:appuser /app

USER appuser

EXPOSE 5000

# 使用 gunicorn 作为生产 WSGI 服务器
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "app:app"]
```

创建 `.dockerignore`：

```
.git
__pycache__
*.pyc
.env
```

---

## 步骤 4: 创建 Docker Compose 配置

创建 `compose.yaml`：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
    environment:
      - APP_ENV=production
    restart: unless-stopped
    networks:
      - app-network
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:5000/health"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 10s

  nginx:
    image: nginx:1.25-alpine
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx/nginx.conf:/etc/nginx/nginx.conf:ro
      - ./nginx/conf.d:/etc/nginx/conf.d:ro
      - ./certbot/conf:/etc/letsencrypt:ro
      - ./certbot/www:/var/www/certbot:ro
    depends_on:
      - web
    restart: unless-stopped
    networks:
      - app-network

  certbot:
    image: certbot/certbot
    volumes:
      - ./certbot/conf:/etc/letsencrypt
      - ./certbot/www:/var/www/certbot
    entrypoint: "/bin/sh -c 'trap exit TERM; while :; do certbot renew; sleep 12h & wait $${!}; done;'"
    restart: unless-stopped
    networks:
      - app-network

networks:
  app-network:
    driver: bridge
```

---

## 步骤 5: 配置 Nginx

### 5.1 创建 Nginx 配置目录

```bash
mkdir -p ~/compose-deploy-lab/nginx/conf.d
mkdir -p ~/compose-deploy-lab/certbot/conf
mkdir -p ~/compose-deploy-lab/certbot/www
```

### 5.2 创建 Nginx 主配置

创建 `nginx/nginx.conf`：

```nginx
user nginx;
worker_processes auto;

error_log /var/log/nginx/error.log warn;
pid /var/run/nginx.pid;

events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" "$http_x_forwarded_for"';

    access_log /var/log/nginx/access.log main;

    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    keepalive_timeout 65;
    types_hash_max_size 2048;

    # 包含其他配置
    include /etc/nginx/conf.d/*.conf;
}
```

### 5.3 创建初始 HTTP 配置（用于获取证书）

创建 `nginx/conf.d/default.conf`：

```nginx
server {
    listen 80;
    server_name your-domain.com www.your-domain.com;

    # Let's Encrypt 验证
    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    # 重定向 HTTP 到 HTTPS（获取证书后启用）
    # location / {
    #     return 301 https://$server_name$request_uri;
    # }

    # 临时：直接代理到应用（获取证书前使用）
    location / {
        proxy_pass http://web:5000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

---

## 步骤 6: 部署应用

### 6.1 启动应用（HTTP）

```bash
cd ~/compose-deploy-lab

# 构建并启动
docker compose up -d --build

# 查看状态
docker compose ps

# 查看日志
docker compose logs -f
```

### 6.2 测试 HTTP 访问

```bash
# 在本地测试
curl http://<ECS公网IP>/

# 输出示例：
# {
#   "environment": "production",
#   "hostname": "compose-deploy-lab-web-1",
#   "message": "Hello from ECS deployed app!",
#   "timestamp": "2024-01-15T10:30:45.123456"
# }
```

---

## 步骤 7: 配置 SSL 证书

### 7.1 配置域名解析

1. 在域名控制台，添加 DNS 解析记录：
   - 记录类型：A
   - 主机记录：@（或 www）
   - 记录值：ECS 公网 IP
   - TTL：10 分钟

2. 等待 DNS 生效（通常几分钟）

```bash
# 验证 DNS 解析
dig your-domain.com
# 应该看到你的 ECS IP
```

### 7.2 获取 SSL 证书

```bash
# 停止 nginx 以便使用 standalone 模式
docker compose stop nginx

# 使用 certbot 获取证书
docker run --rm -it \
  -v ~/compose-deploy-lab/certbot/conf:/etc/letsencrypt \
  -v ~/compose-deploy-lab/certbot/www:/var/www/certbot \
  certbot/certbot certonly \
  --webroot \
  --webroot-path=/var/www/certbot \
  --email your-email@example.com \
  --agree-tos \
  --no-eff-email \
  -d your-domain.com \
  -d www.your-domain.com

# 启动 nginx
docker compose start nginx
```

### 7.3 更新 Nginx 配置启用 HTTPS

创建 `nginx/conf.d/ssl.conf`：

```nginx
# HTTP 重定向到 HTTPS
server {
    listen 80;
    server_name your-domain.com www.your-domain.com;

    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    location / {
        return 301 https://$server_name$request_uri;
    }
}

# HTTPS 配置
server {
    listen 443 ssl http2;
    server_name your-domain.com www.your-domain.com;

    # SSL 证书
    ssl_certificate /etc/letsencrypt/live/your-domain.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/your-domain.com/privkey.pem;

    # SSL 配置
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 10m;

    # 安全头
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    add_header X-Frame-Options DENY;
    add_header X-Content-Type-Options nosniff;
    add_header X-XSS-Protection "1; mode=block";

    # 代理到应用
    location / {
        proxy_pass http://web:5000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-Port $server_port;
    }
}
```

删除旧的配置文件：

```bash
rm ~/compose-deploy-lab/nginx/conf.d/default.conf
```

### 7.4 重启 Nginx 应用配置

```bash
docker compose restart nginx

# 查看日志确认配置正确
docker compose logs nginx
```

### 7.5 测试 HTTPS

```bash
# 测试 HTTPS
curl -I https://your-domain.com

# 输出应该包含：
# HTTP/2 200
# strict-transport-security: max-age=31536000; includeSubDomains
```

浏览器访问：`https://your-domain.com`

---

## 步骤 8: 配置自动续期

### 8.1 测试续期命令

```bash
# 测试续期（不会实际续期）
docker compose run --rm certbot renew --dry-run

# 实际续期
docker compose run --rm certbot renew
```

### 8.2 配置定时任务

创建 `renew-cert.sh` 脚本：

```bash
#!/bin/bash
cd ~/compose-deploy-lab
docker compose run --rm certbot renew
docker compose exec nginx nginx -s reload
```

```bash
chmod +x renew-cert.sh
```

添加到 crontab：

```bash
# 编辑 crontab
crontab -e

# 添加以下行（每天凌晨 3 点检查续期）
0 3 * * * /root/compose-deploy-lab/renew-cert.sh >> /var/log/cert-renew.log 2>&1
```

---

## 验证方法

### 1. 检查服务状态

```bash
# 所有服务应该运行
docker compose ps

# 检查健康状态
docker compose ps --format "table {{.Name}}\t{{.Status}}"
```

### 2. 测试 HTTP 和 HTTPS

```bash
# HTTP 应该重定向到 HTTPS
curl -I http://your-domain.com
# 应该看到 301 重定向

# HTTPS 应该正常工作
curl https://your-domain.com
# 应该看到应用响应
```

### 3. 检查 SSL 证书

```bash
# 查看证书信息
echo | openssl s_client -connect your-domain.com:443 -servername your-domain.com 2>/dev/null | openssl x509 -noout -dates

# 输出示例：
# notBefore=Jan 15 00:00:00 2024 GMT
# notAfter=Apr 15 00:00:00 2024 GMT
```

### 4. 在线测试 SSL

访问以下在线工具测试 SSL 配置：
- SSL Labs: https://www.ssllabs.com/ssltest/
- 目标评级：A 或 A+

### 5. 测试自动续期

```bash
# 查看 crontab
crontab -l

# 手动测试续期脚本
./renew-cert.sh
```

---

## 思考题

1. **为什么需要使用 Nginx 反向代理？** 直接用 Gunicorn 暴露端口有什么问题？

2. **Let's Encrypt 证书的有效期是多久？** 为什么需要自动续期？

3. **`proxy_set_header X-Forwarded-For` 的作用是什么？** 如果不设置会怎样？

4. **安全组的作用是什么？** 与 iptables 有什么区别？

5. **如何监控这个部署？** 可以添加哪些监控指标？

6. **如何实现零停机更新？** 更新镜像时如何保证服务不中断？

---

## 清理步骤

### 删除 ECS 资源

```bash
# 停止并删除容器
docker compose down

# 删除项目目录
rm -rf ~/compose-deploy-lab

# 删除 Docker 镜像（可选）
docker rmi $(docker images -q)
```

### 释放阿里云资源

1. 在 ECS 控制台，停止并释放实例
2. 在域名控制台，删除 DNS 解析记录（可选）
3. 在 VPC 控制台，删除相关资源（可选）

### 删除本地配置

```bash
# 删除 SSH known_hosts 中的 ECS 记录
ssh-keygen -R <ECS公网IP>
```

---

## 进阶挑战

1. 配置多实例部署，使用 Nginx 负载均衡
2. 添加 Redis 缓存层
3. 配置数据库主从复制
4. 实现蓝绿部署或滚动更新
5. 配置 Prometheus + Grafana 监控
6. 使用阿里云 SLB（负载均衡）替代 Nginx
7. 配置日志收集到阿里云 SLS

```yaml
# 添加监控栈示例
services:
  prometheus:
    image: prom/prometheus:latest
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    networks:
      - app-network

  grafana:
    image: grafana/grafana:latest
    volumes:
      - grafana_data:/var/lib/grafana
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=${GRAFANA_PASSWORD:-admin}
    networks:
      - app-network
    labels:
      - "traefik.enable=true"

volumes:
  prometheus_data:
  grafana_data:
```

---

## 故障排查

### 问题 1: 无法访问 80/443 端口

**解决**：
1. 检查安全组规则是否开放了端口
2. 检查 ECS 防火墙：`sudo ufw status`
3. 检查 Nginx 是否运行：`docker compose ps`

### 问题 2: SSL 证书获取失败

**解决**：
1. 确认域名解析已生效：`dig your-domain.com`
2. 确认 80 端口可访问：`curl http://your-domain.com`
3. 检查 certbot 日志：`docker compose logs certbot`

### 问题 3: 502 Bad Gateway

**解决**：
1. 检查 web 服务是否健康：`docker compose logs web`
2. 检查 Nginx 配置：`docker compose exec nginx nginx -t`
3. 确认网络连通：`docker compose exec nginx curl http://web:5000/health`

### 问题 4: 证书续期失败

**解决**：
1. 手动测试续期：`docker compose run --rm certbot renew --dry-run`
2. 检查 webroot 路径是否正确
3. 确认 80 端口可访问 `/.well-known/acme-challenge/`
