# Lab 01: 搭建完整开发环境

## 实验目标

完成本实验后，你将能够：
- 使用 Docker Compose 编排多服务应用
- 配置服务依赖和健康检查
- 实现源码热更新（hot-reload）
- 配置容器间网络通信
- 使用 Volume 持久化数据
- 搭建 Flask + MySQL + Redis + phpMyAdmin 完整开发环境

## 前置条件

- 已安装 Docker 和 Docker Compose（V2）
- 了解 Docker 基础命令
- 了解 Python/Flask 基础
- 了解 MySQL 和 Redis 基础

## 实验环境准备

创建项目目录：

```bash
mkdir -p ~/compose-dev-lab && cd ~/compose-dev-lab
```

---

## 步骤 1: 创建 Flask 应用

### 1.1 创建应用代码

创建 `app.py`：

```python
from flask import Flask, jsonify
import redis
import pymysql
from datetime import datetime
import os

app = Flask(__name__)

# Redis 连接
redis_client = redis.Redis(
    host=os.getenv('REDIS_HOST', 'redis'),
    port=int(os.getenv('REDIS_PORT', 6379)),
    db=0,
    decode_responses=True
)

# MySQL 连接
def get_db_connection():
    return pymysql.connect(
        host=os.getenv('DB_HOST', 'db'),
        port=int(os.getenv('DB_PORT', 3306)),
        user=os.getenv('DB_USER', 'root'),
        password=os.getenv('DB_PASSWORD', 'devpass'),
        database=os.getenv('DB_NAME', 'appdb'),
        cursorclass=pymysql.cursors.DictCursor
    )

@app.route('/')
def home():
    # 增加访问计数
    visits = redis_client.incr('visits')
    return jsonify({
        "message": "Hello from Flask!",
        "visits": visits,
        "timestamp": datetime.now().isoformat()
    })

@app.route('/health')
def health():
    """健康检查端点"""
    try:
        # 检查 Redis
        redis_client.ping()
        redis_status = "healthy"
    except Exception as e:
        redis_status = f"unhealthy: {str(e)}"

    try:
        # 检查 MySQL
        conn = get_db_connection()
        conn.ping()
        conn.close()
        db_status = "healthy"
    except Exception as e:
        db_status = f"unhealthy: {str(e)}"

    status = "healthy" if redis_status == "healthy" and db_status == "healthy" else "degraded"
    status_code = 200 if status == "healthy" else 503

    return jsonify({
        "status": status,
        "redis": redis_status,
        "database": db_status
    }), status_code

@app.route('/users', methods=['GET'])
def get_users():
    """从数据库获取用户"""
    try:
        conn = get_db_connection()
        with conn.cursor() as cursor:
            cursor.execute("SELECT id, name, email FROM users")
            users = cursor.fetchall()
        conn.close()
        return jsonify({"users": users})
    except Exception as e:
        return jsonify({"error": str(e)}), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
```

### 1.2 创建依赖文件

创建 `requirements.txt`：

```
Flask==3.0.0
redis==5.0.1
pymysql==1.1.0
cryptography==41.0.7
```

### 1.3 创建数据库初始化脚本

创建 `init.sql`：

```sql
-- 创建用户表
CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 插入测试数据
INSERT INTO users (name, email) VALUES
    ('Alice', 'alice@example.com'),
    ('Bob', 'bob@example.com'),
    ('Charlie', 'charlie@example.com');
```

---

## 步骤 2: 创建 Dockerfile

创建 `Dockerfile.dev`：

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

# 使用 Flask 开发服务器，启用热重载
CMD ["flask", "run", "--host=0.0.0.0", "--reload"]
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
```

---

## 步骤 3: 创建 Docker Compose 配置

创建 `compose.yaml`：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile.dev
    ports:
      - "5000:5000"
    volumes:
      # 挂载源码目录，实现热更新
      - .:/app
      # 排除缓存目录
      - /app/__pycache__
    environment:
      - FLASK_ENV=development
      - FLASK_DEBUG=1
      - DB_HOST=db
      - DB_PORT=3306
      - DB_USER=root
      - DB_PASSWORD=devpass
      - DB_NAME=appdb
      - REDIS_HOST=redis
      - REDIS_PORT=6379
    depends_on:
      db:
        condition: service_healthy
      redis:
        condition: service_healthy
    networks:
      - backend
    restart: unless-stopped

  db:
    image: mysql:8.0
    ports:
      - "3306:3306"
    environment:
      MYSQL_ROOT_PASSWORD: devpass
      MYSQL_DATABASE: appdb
    volumes:
      # 持久化 MySQL 数据
      - mysql_data:/var/lib/mysql
      # 挂载初始化脚本
      - ./init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "-u", "root", "-p$$MYSQL_ROOT_PASSWORD"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 30s
    networks:
      - backend
    restart: unless-stopped

  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"
    volumes:
      # 持久化 Redis 数据
      - redis_data:/data
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 5s
      retries: 5
    networks:
      - backend
    restart: unless-stopped

  phpmyadmin:
    image: phpmyadmin/phpmyadmin:latest
    ports:
      - "8080:80"
    environment:
      PMA_HOST: db
      PMA_PORT: 3306
      PMA_USER: root
      PMA_PASSWORD: devpass
    depends_on:
      - db
    networks:
      - backend
    profiles:
      - tools
    restart: unless-stopped

volumes:
  mysql_data:
  redis_data:

networks:
  backend:
    driver: bridge
```

---

## 步骤 4: 启动开发环境

### 4.1 启动核心服务

```bash
# 启动 web、db、redis
docker compose up -d

# 查看服务状态
docker compose ps

# 查看日志
docker compose logs -f
```

预期输出：

```
NAME              SERVICE   STATUS
compose-dev-lab-db-1      db      Up (healthy)
compose-dev-lab-redis-1   redis   Up (healthy)
compose-dev-lab-web-1     web     Up
```

### 4.2 启动工具服务（phpMyAdmin）

```bash
# 启动 phpMyAdmin
docker compose --profile tools up -d

# 查看状态
docker compose ps
```

---

## 步骤 5: 测试应用功能

### 5.1 测试主页面

```bash
# 访问主页面
curl http://localhost:5000/

# 输出示例：
# {
#   "message": "Hello from Flask!",
#   "timestamp": "2024-01-15T10:30:45.123456",
#   "visits": 1
# }

# 再次访问，visits 应该增加
curl http://localhost:5000/
```

### 5.2 测试健康检查

```bash
curl http://localhost:5000/health

# 输出示例：
# {
#   "database": "healthy",
#   "redis": "healthy",
#   "status": "healthy"
# }
```

### 5.3 测试数据库访问

```bash
curl http://localhost:5000/users

# 输出示例：
# {
#   "users": [
#     {"email": "alice@example.com", "id": 1, "name": "Alice"},
#     {"email": "bob@example.com", "id": 2, "name": "Bob"},
#     {"email": "charlie@example.com", "id": 3, "name": "Charlie"}
#   ]
# }
```

### 5.4 测试热更新

修改 `app.py`，添加一个新路由：

```python
@app.route('/test')
def test():
    return jsonify({"message": "Hot reload works!"})
```

保存文件后，无需重启容器，直接访问：

```bash
curl http://localhost:5000/test
# 应该立即生效
```

### 5.5 访问 phpMyAdmin

浏览器打开：`http://localhost:8080`

使用以下凭据登录：
- 用户名：root
- 密码：devpass

---

## 步骤 6: 常用操作

### 6.1 查看日志

```bash
# 查看所有服务日志
docker compose logs

# 查看特定服务日志
docker compose logs web
docker compose logs db

# 实时跟踪日志
docker compose logs -f web

# 查看最后 50 行
docker compose logs --tail 50 web
```

### 6.2 进入容器

```bash
# 进入 web 容器
docker compose exec web bash

# 在容器中执行命令
docker compose exec db mysql -u root -pdevpass appdb -e "SELECT * FROM users;"
docker compose exec redis redis-cli ping
```

### 6.3 重启服务

```bash
# 重启单个服务
docker compose restart web

# 重新构建并重启
docker compose up -d --build web
```

### 6.4 停止和启动

```bash
# 停止所有服务（保留数据）
docker compose stop

# 启动已停止的服务
docker compose start

# 完全删除容器和网络（保留 volumes）
docker compose down

# 删除容器、网络和 volumes（会丢失数据！）
docker compose down -v
```

---

## 步骤 7: 环境变量管理

### 7.1 使用 .env 文件

创建 `.env` 文件：

```bash
# 数据库配置
DB_HOST=db
DB_PORT=3306
DB_USER=root
DB_PASSWORD=devpass
DB_NAME=appdb

# Redis 配置
REDIS_HOST=redis
REDIS_PORT=6379

# Flask 配置
FLASK_ENV=development
FLASK_DEBUG=1
```

修改 `compose.yaml`，使用 `.env` 文件：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile.dev
    ports:
      - "5000:5000"
    volumes:
      - .:/app
      - /app/__pycache__
    env_file:
      - .env
    depends_on:
      db:
        condition: service_healthy
      redis:
        condition: service_healthy
    networks:
      - backend
    restart: unless-stopped

  db:
    image: mysql:8.0
    ports:
      - "3306:3306"
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD}
      MYSQL_DATABASE: ${DB_NAME}
    volumes:
      - mysql_data:/var/lib/mysql
      - ./init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost"]
      interval: 10s
      timeout: 5s
      retries: 5
    networks:
      - backend
    restart: unless-stopped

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
    networks:
      - backend
    restart: unless-stopped

  phpmyadmin:
    image: phpmyadmin/phpmyadmin:latest
    ports:
      - "8080:80"
    environment:
      PMA_HOST: db
      PMA_PORT: 3306
      PMA_USER: ${DB_USER}
      PMA_PASSWORD: ${DB_PASSWORD}
    depends_on:
      - db
    networks:
      - backend
    profiles:
      - tools
    restart: unless-stopped

volumes:
  mysql_data:
  redis_data:

networks:
  backend:
    driver: bridge
```

### 7.2 覆盖环境变量

```bash
# 使用环境变量覆盖 .env 中的值
DB_PASSWORD=production_pass docker compose up -d
```

---

## 验证方法

### 1. 服务状态检查

```bash
# 所有服务应该运行
docker compose ps

# 检查健康状态
docker compose ps --format "table {{.Name}}\t{{.Status}}"
```

### 2. 功能测试

```bash
# 测试所有端点
curl http://localhost:5000/
curl http://localhost:5000/health
curl http://localhost:5000/users
```

### 3. 热更新测试

修改 `app.py` 后，无需重启即可看到效果。

### 4. 数据持久化测试

```bash
# 停止并删除容器
docker compose down

# 重新启动
docker compose up -d

# 访问次数应该从 0 开始（Redis 数据持久化）
curl http://localhost:5000/

# 用户数据应该还在（MySQL 数据持久化）
curl http://localhost:5000/users
```

### 5. 网络隔离测试

```bash
# 进入 web 容器
docker compose exec web bash

# 可以访问 db 和 redis
curl db:3306
redis-cli -h redis ping

# 退出容器
exit
```

---

## 思考题

1. **`depends_on` 的 `service_started` 和 `service_healthy` 有什么区别？** 为什么数据库要使用 `service_healthy`？

2. **Volume 挂载 `.:/app` 的作用是什么？** 为什么生产环境不需要这个配置？

3. **为什么需要 `profiles: ["tools"]`？** 如何在不同场景下按需启动服务？

4. **`networks` 配置的作用是什么？** 如果不配置网络，服务间能否通信？

5. **健康检查的 `start_period` 有什么作用？** 为什么数据库需要较长的 `start_period`？

6. **如何为这个开发环境添加监控？** 可以添加哪些监控服务？

---

## 清理步骤

```bash
# 停止所有服务
docker compose stop

# 删除容器和网络（保留数据）
docker compose down

# 删除容器、网络和 volumes（完全清理）
docker compose down -v

# 删除实验目录（可选）
cd ~ && rm -rf ~/compose-dev-lab
```

---

## 进阶挑战

1. 添加 Nginx 反向代理，统一入口
2. 配置日志轮转，限制日志文件大小
3. 添加 Redis Commander 可视化工具
4. 配置多阶段构建，区分开发和生产环境
5. 添加 Prometheus + Grafana 监控栈

```yaml
# 添加监控栈示例
services:
  prometheus:
    image: prom/prometheus:latest
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    networks:
      - backend
    profiles:
      - monitoring

  grafana:
    image: grafana/grafana:latest
    volumes:
      - grafana_data:/var/lib/grafana
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin
    ports:
      - "3000:3000"
    networks:
      - backend
    profiles:
      - monitoring

volumes:
  prometheus_data:
  grafana_data:
```
