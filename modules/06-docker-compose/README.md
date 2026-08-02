# Module 06: Docker Compose 多容器编排

> 预计学习时间：4 天

## 学习目标

完成本模块后，你将能够：
- 使用 Docker Compose 编排多容器应用
- 配置服务依赖和健康检查
- 管理容器间网络和环境变量
- 搭建完整的本地开发环境
- 理解 Compose 在生产环境中的局限和迁移路径

---

## 1. Compose 基础

### 1.1 为什么需要 Compose

当应用由多个服务组成（Web + DB + Cache + Queue），用 `docker run` 逐个启动很繁琐。Docker Compose 用一个 YAML 文件定义所有服务，一条命令启动全部。

```bash
# 没有 Compose — 需要手动执行多条命令
docker network create myapp
docker run -d --name db --network myapp -v pgdata:/var/lib/postgresql/data postgres:16
docker run -d --name redis --network myapp redis:7
docker run -d --name web --network myapp -p 8000:8000 -e DATABASE_URL=postgresql://user:pass@db:5432/mydb myapp

# 使用 Compose — 一条命令
docker compose up -d
```

### 1.2 compose.yaml 结构

```yaml
services:
  web:
    build: .
    ports:
      - "8000:8000"
    environment:
      - DATABASE_URL=postgresql://user:pass@db:5432/mydb
    depends_on:
      db:
        condition: service_healthy

  db:
    image: postgres:16-alpine
    volumes:
      - pgdata:/var/lib/postgresql/data
    environment:
      POSTGRES_USER: user
      POSTGRES_PASSWORD: pass
      POSTGRES_DB: mydb
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U user"]
      interval: 5s
      timeout: 5s
      retries: 5

  redis:
    image: redis:7-alpine
    volumes:
      - redisdata:/data

volumes:
  pgdata:
  redisdata:
```

### 1.3 常用命令

```bash
docker compose up -d                # 后台启动所有服务
docker compose down                 # 停止并删除容器和网络
docker compose down -v              # 同时删除 volumes
docker compose ps                   # 查看服务状态
docker compose logs -f web          # 查看特定服务日志
docker compose logs --tail 50       # 所有服务最后 50 行
docker compose exec web bash        # 进入服务容器
docker compose exec web python manage.py migrate  # 在容器中执行命令
docker compose build                # 重新构建镜像
docker compose build --no-cache web # 不使用缓存重建
docker compose restart web          # 重启单个服务
docker compose up -d --scale web=3  # 扩展服务实例
docker compose top                  # 查看各服务的进程
docker compose stats                # 查看资源使用
```

### 1.4 Compose V2

Docker Compose V2 是 Go 重写的版本，作为 Docker CLI 插件集成：

```bash
# V1（旧版，Python 编写）
docker-compose up -d                # 注意有连字符

# V2（新版，Docker CLI 插件）
docker compose up -d                # 无连字符

# V2 改进：
# - 更好的性能
# - 实时日志输出
# - 与 Docker CLI 命令风格一致
# - 支持 Docker BuildKit
```

---

## 2. 服务依赖与健康检查

### 2.1 depends_on

```yaml
services:
  web:
    build: .
    depends_on:
      db:
        condition: service_healthy      # 等待 db 健康检查通过
      redis:
        condition: service_started      # 等待 redis 启动即可

  db:
    image: postgres:16-alpine
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 30s                 # 启动宽限期
```

**注意**：`depends_on` 只控制启动顺序，不保证服务真正就绪。配合 `healthcheck` 才能确保依赖服务可用。

### 2.2 健康检查模式

```yaml
# HTTP 健康检查
healthcheck:
  test: ["CMD", "curl", "-f", "http://localhost:8080/health"]
  interval: 30s
  timeout: 10s
  retries: 3

# TCP 健康检查
healthcheck:
  test: ["CMD-SHELL", "nc -z localhost 3306 || exit 1"]
  interval: 10s
  timeout: 5s
  retries: 5

# 自定义脚本
healthcheck:
  test: ["CMD", "/app/healthcheck.sh"]
  interval: 15s
  timeout: 5s
  retries: 3
  start_period: 60s
```

### 2.3 等待服务就绪的替代方案

当 `depends_on` + `healthcheck` 不够用时（例如需要等待数据库迁移完成），可以使用 `wait-for-it` 脚本：

```bash
# 在应用镜像中包含 wait-for-it.sh
# https://github.com/vishnubob/wait-for-it
```

```yaml
services:
  web:
    build: .
    command: ["./wait-for-it.sh", "db:5432", "--", "python", "app.py"]
    depends_on:
      - db
```

---

## 3. 网络与环境变量

### 3.1 网络

```yaml
services:
  web:
    build: .
    networks:
      - frontend
      - backend          # web 同时在两个网络中

  api:
    build: ./api
    networks:
      - backend

  db:
    image: postgres:16
    networks:
      - backend           # db 只在 backend 网络

  nginx:
    image: nginx:alpine
    networks:
      - frontend
    ports:
      - "80:80"

networks:
  frontend:
    driver: bridge
  backend:
    driver: bridge
    internal: true        # internal 网络不能访问外网
```

同一网络中的容器可以通过**服务名**互相访问（Docker 内置 DNS）。

```
┌─── 网络拓扑 ──────────────────────────────────────┐
│                                                     │
│  frontend network (bridge)                          │
│  ┌──────────┐              ┌──────────┐            │
│  │  nginx   │              │   web    │            │
│  │  :80     │              │  :8000   │            │
│  └──────────┘              └────┬─────┘            │
│       ↕ 80                      │                   │
│  ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─│─ ─ ─ ─ ─ ─ ─   │
│                                  │                   │
│  backend network (internal)      │                   │
│                                  │                   │
│  ┌──────────┐    ┌──────────┐   │  ┌──────────┐   │
│  │   api    │    │   db     │   │  │  redis   │   │
│  │  :8080   │    │  :5432   │   │  │  :6379   │   │
│  └──────────┘    └──────────┘   │  └──────────┘   │
│       ↕              ↕          │       ↕          │
│  ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─   │
└─────────────────────────────────────────────────────┘
```

### 3.2 环境变量管理

```yaml
# 方式 1: 直接定义
services:
  web:
    environment:
      - DATABASE_URL=postgresql://user:pass@db:5432/mydb
      - REDIS_URL=redis://redis:6379

# 方式 2: 使用 .env 文件
services:
  web:
    env_file:
      - .env

# .env 文件（不要提交到 Git！）
DATABASE_URL=postgresql://user:pass@db:5432/mydb
REDIS_URL=redis://redis:6379
SECRET_KEY=my-secret-key

# 方式 3: env_file + environment 覆盖
services:
  web:
    env_file:
      - .env              # 加载通用变量
    environment:
      - DEBUG=true         # 覆盖特定变量
```

### 3.3 变量插值

```yaml
services:
  web:
    image: ${IMAGE_REGISTRY:-registry.cn-hangzhou.aliyuncs.com}/${IMAGE_NAME:-myapp}:${IMAGE_TAG:-latest}
    ports:
      - "${WEB_PORT:-8000}:8000"
    environment:
      - APP_ENV=${APP_ENV:-development}
```

```bash
# .env 文件定义变量
IMAGE_REGISTRY=registry.cn-hangzhou.aliyuncs.com
IMAGE_NAME=myapp
IMAGE_TAG=v1.0.0
WEB_PORT=8000
APP_ENV=production

# 命令行覆盖
IMAGE_TAG=v2.0.0 docker compose up -d
```

---

## 4. 构建配置

### 4.1 Build Context

```yaml
services:
  web:
    build:
      context: ./web              # 构建上下文目录
      dockerfile: Dockerfile.dev  # 指定 Dockerfile
      args:                       # 构建参数
        - NODE_ENV=development
        - APP_VERSION=1.0.0
      target: development         # 多阶段构建的目标阶段
      cache_from:
        - registry.cn-hangzhou.aliyuncs.com/ns/myapp:cache
```

### 4.2 开发 vs 生产构建

```yaml
# compose.yaml — 开发环境
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile.dev
      target: development
    volumes:
      - .:/app                    # 挂载源码
    command: npm run dev

# compose.prod.yaml — 生产环境
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
      target: production
    restart: unless-stopped
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"
```

```bash
# 开发
docker compose up -d

# 生产
docker compose -f compose.yaml -f compose.prod.yaml up -d
```

---

## 5. Profiles

Profiles 允许按需启动特定服务：

```yaml
services:
  web:
    build: .
    ports:
      - "8000:8000"

  db:
    image: postgres:16-alpine

  # 仅在开发时需要
  phpmyadmin:
    image: phpmyadmin/phpmyadmin
    profiles: ["dev"]
    ports:
      - "8080:80"

  # 仅在调试时需要
  redis-commander:
    image: rediscommander/redis-commander
    profiles: ["debug"]
    ports:
      - "8081:8081"

  # 监控栈
  prometheus:
    image: prom/prometheus
    profiles: ["monitoring"]
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml

  grafana:
    image: grafana/grafana
    profiles: ["monitoring"]
    ports:
      - "3000:3000"
```

```bash
docker compose up -d                          # 只启动 web + db
docker compose --profile dev up -d            # 启动 web + db + phpmyadmin
docker compose --profile monitoring up -d     # 启动 web + db + prometheus + grafana
docker compose --profile dev --profile monitoring up -d  # 全部
```

---

## 6. Override 文件

Docker Compose 自动加载 `docker-compose.override.yaml`，用于本地开发覆盖：

```yaml
# compose.yaml — 基础配置
services:
  web:
    build: .
    environment:
      - APP_ENV=production
      - LOG_LEVEL=warning
```

```yaml
# compose.override.yaml — 自动加载的开发覆盖
services:
  web:
    volumes:
      - .:/app                    # 挂载源码
    environment:
      - APP_ENV=development       # 覆盖环境变量
      - LOG_LEVEL=debug
      - DEBUG=true
    ports:
      - "8000:8000"               # 开发时暴露端口
    command: python manage.py runserver 0.0.0.0:8000
```

```bash
# 自动加载 override
docker compose up -d

# 不使用 override（模拟生产）
docker compose --no-config compose.override.yaml up -d
# 或
docker compose -f compose.yaml up -d
```

---

## 7. 完整开发环境示例

### 7.1 Python Flask + MySQL + Redis

```yaml
# compose.yaml - Python Flask + MySQL + Redis 开发环境
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile.dev
    ports:
      - "5000:5000"
    volumes:
      - .:/app                  # 挂载源码，修改实时生效
      - /app/__pycache__        # 排除缓存目录
    environment:
      - FLASK_ENV=development
      - DATABASE_URL=mysql://root:devpass@db:3306/appdb
      - REDIS_URL=redis://redis:6379/0
    depends_on:
      db:
        condition: service_healthy
      redis:
        condition: service_healthy
    command: flask run --host=0.0.0.0 --reload

  db:
    image: mysql:8.0
    ports:
      - "3306:3306"             # 暴露给宿主机，方便本地工具连接
    environment:
      MYSQL_ROOT_PASSWORD: devpass
      MYSQL_DATABASE: appdb
    volumes:
      - mysql_data:/var/lib/mysql
      - ./init.sql:/docker-entrypoint-initdb.d/init.sql
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost"]
      interval: 10s
      timeout: 5s
      retries: 5

  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"
    volumes:
      - redis_data:/data
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 5s
      retries: 5

  # 可选：phpMyAdmin 方便管理数据库
  phpmyadmin:
    image: phpmyadmin/phpmyadmin
    ports:
      - "8080:80"
    environment:
      PMA_HOST: db
      PMA_USER: root
      PMA_PASSWORD: devpass
    depends_on:
      - db
    profiles: ["tools"]

volumes:
  mysql_data:
  redis_data:
```

### 7.2 Node.js + MongoDB + Redis

```yaml
services:
  api:
    build:
      context: .
      dockerfile: Dockerfile.dev
    ports:
      - "3000:3000"
    volumes:
      - .:/app
      - /app/node_modules
    environment:
      - NODE_ENV=development
      - MONGO_URI=mongodb://mongo:27017/myapp
      - REDIS_URL=redis://redis:6379
    depends_on:
      mongo:
        condition: service_healthy
      redis:
        condition: service_started
    command: npm run dev

  mongo:
    image: mongo:7
    ports:
      - "27017:27017"
    volumes:
      - mongo_data:/data/db
    healthcheck:
      test: ["CMD", "mongosh", "--eval", "db.adminCommand('ping')"]
      interval: 10s
      timeout: 5s
      retries: 5

  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"

volumes:
  mongo_data:
```

---

## 8. 生产环境注意事项

### 8.1 部署模式

- **不要**在生产环境使用 `docker compose up`，使用 K8s 或 Swarm
- 固定镜像版本（`postgres:16.1-alpine` 而非 `postgres:latest`）
- 使用 `restart: unless-stopped` 确保容器异常退出后重启
- 配置日志驱动限制日志大小

```yaml
services:
  web:
    image: myapp:1.2.3              # 固定版本
    restart: unless-stopped
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"
    deploy:
      replicas: 2
      resources:
        limits:
          cpus: "0.5"
          memory: 512M
```

### 8.2 配合 Nginx 反向代理

```yaml
services:
  nginx:
    image: nginx:1.25-alpine
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx/nginx.conf:/etc/nginx/nginx.conf:ro
      - ./nginx/conf.d:/etc/nginx/conf.d:ro
      - ./certbot/conf:/etc/letsencrypt:ro
    depends_on:
      - web
      - api

  web:
    image: myapp-frontend:1.2.3
    restart: unless-stopped

  api:
    image: myapp-api:1.2.3
    restart: unless-stopped
```

```nginx
# nginx/conf.d/default.conf
upstream api_backend {
    server api:8080;
}

server {
    listen 80;
    server_name example.com;

    location / {
        proxy_pass http://web:3000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }

    location /api/ {
        proxy_pass http://api_backend;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```

### 8.3 配合监控栈

```yaml
services:
  # 你的应用...
  web:
    image: myapp:1.2.3

  # 监控栈
  prometheus:
    image: prom/prometheus:v2.49.1
    volumes:
      - ./monitoring/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.retention.time=7d'

  grafana:
    image: grafana/grafana:10.3.1
    volumes:
      - grafana_data:/var/lib/grafana
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin
    ports:
      - "3000:3000"

  cadvisor:
    image: gcr.io/cadvisor/cadvisor:v0.49.1
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
    deploy:
      resources:
        limits:
          memory: 128M

volumes:
  prometheus_data:
  grafana_data:
```

---

## 9. Docker Swarm 简介

Docker Swarm 是 Docker 内置的集群编排工具，适合简单的生产部署：

```bash
# 初始化 Swarm 集群
docker swarm init

# 加入节点
docker swarm join --token <token> <manager-ip>:2377

# 部署服务
docker service create --replicas 3 -p 80:8080 myapp:v1

# 使用 stack 部署（兼容 compose.yaml）
docker stack deploy -c compose.yaml myapp
```

```yaml
# compose.yaml 中添加 deploy 配置
services:
  web:
    image: myapp:v1
    deploy:
      replicas: 3
      update_config:
        parallelism: 1            # 每次更新 1 个
        delay: 10s                # 每批间隔 10s
        failure_action: rollback  # 失败时回滚
      rollback_config:
        parallelism: 1
        delay: 5s
      resources:
        limits:
          cpus: "0.5"
          memory: 256M
        reservations:
          cpus: "0.25"
          memory: 128M
      placement:
        constraints:
          - node.role == worker   # 只在 worker 节点运行
```

**Swarm vs Kubernetes**：

| 特性 | Docker Swarm | Kubernetes |
|------|-------------|------------|
| 复杂度 | 低 | 高 |
| 学习曲线 | 平缓 | 陡峭 |
| 功能丰富度 | 基础 | 全面 |
| 社区生态 | 较小 | 庞大 |
| 适用场景 | 小型项目、快速部署 | 中大型项目、微服务 |
| 自动扩缩 | 不支持 | HPA/VPA |
| 自愈能力 | 基础 | 强（自动重启/调度） |

---

## 10. 从 Compose 迁移到 Kubernetes

Compose 和 K8s 的概念对照：

| Compose | Kubernetes | 说明 |
|---------|-----------|------|
| service | Deployment + Service | 一个服务对应一组 Pod + 一个 Service |
| depends_on | initContainers / readinessProbe | K8s 用健康检查代替依赖声明 |
| volumes | PVC | K8s 使用 PersistentVolumeClaim |
| networks | NetworkPolicy | K8s 用 NetworkPolicy 控制网络隔离 |
| environment | ConfigMap / Secret | K8s 将配置和密钥分离管理 |
| ports | Service.ports + Ingress | K8s 通过 Ingress 暴露外部访问 |
| build | 无（需提前构建镜像） | K8s 不处理构建，使用 CI/CD |
| scale | replicas / HPA | K8s 支持自动扩缩容 |

### 迁移步骤

```bash
# 1. 使用 kompose 转换（辅助工具）
kompose convert -f compose.yaml

# 输出：
# - web-deployment.yaml
# - web-service.yaml
# - db-deployment.yaml
# - db-service.yaml
# - ...

# 2. 手动调整生成的 YAML
# - 添加 resources limits/requests
# - 配置 readinessProbe/livenessProbe
# - 设置 Ingress
# - 使用 ConfigMap/Secret 管理配置
```

---

## 11. 动手实验

### Lab 1: 搭建完整开发环境

使用 Docker Compose 搭建 Web + MySQL + Redis + phpMyAdmin 的开发环境。

详见 [labs/01-full-dev-env.md](labs/01-full-dev-env.md)

### Lab 2: 多环境 Compose 配置

使用 override 文件和 profiles 管理开发、测试、生产环境配置。

详见 [labs/02-multi-env.md](labs/02-multi-env.md)

### Cloud Lab: ECS 上部署 Compose 应用

在阿里云 ECS 上部署 Docker Compose 应用并配置 Nginx 反向代理。

详见 [cloud-lab/ecs-compose-deploy.md](cloud-lab/ecs-compose-deploy.md)

---

## 下一步

- 自测清单 → [checkpoint.md](checkpoint.md)
- 下一模块 → [Module 07: GitHub Actions CI/CD](../07-github-actions/)
