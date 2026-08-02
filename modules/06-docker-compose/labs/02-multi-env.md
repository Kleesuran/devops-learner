# Lab 02: 多环境 Compose 配置

## 实验目标

完成本实验后，你将能够：
- 使用 override 文件管理不同环境配置
- 使用 profiles 按需启动服务
- 使用多个 `-f` 参数组合配置
- 设计开发、测试、生产环境的差异化配置
- 理解环境变量插值和变量覆盖

## 前置条件

- 已完成 Lab 01（搭建完整开发环境）
- 了解 Docker Compose 基础
- 了解 YAML 语法

## 实验环境准备

创建项目目录：

```bash
mkdir -p ~/compose-multienv-lab && cd ~/compose-multienv-lab
```

### 准备示例应用

创建 `app.py`：

```python
from flask import Flask, jsonify
import os

app = Flask(__name__)

@app.route('/')
def home():
    return jsonify({
        "environment": os.getenv('APP_ENV', 'unknown'),
        "debug": os.getenv('DEBUG', 'false'),
        "log_level": os.getenv('LOG_LEVEL', 'info'),
        "message": "Hello from multi-environment app!"
    })

@app.route('/health')
def health():
    return jsonify({"status": "healthy"}), 200

if __name__ == '__main__':
    debug = os.getenv('DEBUG', 'false').lower() == 'true'
    app.run(host='0.0.0.0', port=5000, debug=debug)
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

CMD ["python", "app.py"]
```

---

## 方法 1: 使用 Override 文件

### 步骤 1: 创建基础配置

创建 `compose.yaml`（基础配置，适用于所有环境）：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
    environment:
      - APP_ENV=production
      - LOG_LEVEL=warning
      - DEBUG=false
    restart: unless-stopped
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"

  db:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD:-devpass}
      MYSQL_DATABASE: ${DB_NAME:-appdb}
    volumes:
      - mysql_data:/var/lib/mysql
    restart: unless-stopped

volumes:
  mysql_data:
```

### 步骤 2: 创建开发环境 override

创建 `compose.override.yaml`（自动加载的开发覆盖）：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
    ports:
      - "5000:5000"
    volumes:
      # 挂载源码，实现热更新
      - .:/app
      - /app/__pycache__
    environment:
      - APP_ENV=development
      - LOG_LEVEL=debug
      - DEBUG=true
    command: flask run --host=0.0.0.0 --reload

  db:
    ports:
      - "3306:3306"
    environment:
      MYSQL_ROOT_PASSWORD: devpass
```

### 步骤 3: 创建生产环境 override

创建 `compose.prod.yaml`（生产环境覆盖）：

```yaml
services:
  web:
    image: myapp:${APP_VERSION:-latest}
    environment:
      - APP_ENV=production
      - LOG_LEVEL=warning
      - DEBUG=false
    deploy:
      replicas: 2
      resources:
        limits:
          cpus: "0.5"
          memory: 512M
        reservations:
          cpus: "0.25"
          memory: 256M

  db:
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD:?必须设置数据库密码}
    deploy:
      resources:
        limits:
          cpus: "1.0"
          memory: 1G
```

### 步骤 4: 使用不同环境

```bash
# 开发环境（自动加载 compose.override.yaml）
docker compose up -d
docker compose ps

# 生产环境（不使用 override）
docker compose -f compose.yaml -f compose.prod.yaml up -d
docker compose ps

# 测试环境（可以创建 compose.test.yaml）
docker compose -f compose.yaml -f compose.test.yaml up -d
```

---

## 方法 2: 使用 Profiles

### 步骤 1: 创建带 profiles 的配置

创建 `compose-profiles.yaml`：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
    ports:
      - "5000:5000"
    environment:
      - APP_ENV=${APP_ENV:-development}
      - LOG_LEVEL=${LOG_LEVEL:-info}
      - DEBUG=${DEBUG:-false}

  db:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD:-devpass}
      MYSQL_DATABASE: ${DB_NAME:-appdb}
    volumes:
      - mysql_data:/var/lib/mysql

  # 开发工具 - 仅在 dev profile 激活时启动
  phpmyadmin:
    image: phpmyadmin/phpmyadmin
    ports:
      - "8080:80"
    environment:
      PMA_HOST: db
      PMA_USER: root
      PMA_PASSWORD: ${DB_PASSWORD:-devpass}
    depends_on:
      - db
    profiles:
      - dev
      - test

  # 测试工具
  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"
    profiles:
      - test

  # 监控工具 - 仅在 monitoring profile 激活时启动
  prometheus:
    image: prom/prometheus:latest
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    profiles:
      - monitoring

  grafana:
    image: grafana/grafana:latest
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin
    volumes:
      - grafana_data:/var/lib/grafana
    profiles:
      - monitoring

  # 调试工具 - 仅在 debug profile 激活时启动
  redis-commander:
    image: rediscommander/redis-commander:latest
    ports:
      - "8081:8081"
    environment:
      - REDIS_HOSTS=local:redis:6379
    depends_on:
      - redis
    profiles:
      - debug

volumes:
  mysql_data:
  prometheus_data:
  grafana_data:
```

### 步骤 2: 使用不同 profiles

```bash
# 只启动核心服务（web + db）
docker compose -f compose-profiles.yaml up -d
docker compose ps

# 开发环境（web + db + phpmyadmin）
docker compose -f compose-profiles.yaml --profile dev up -d
docker compose ps

# 测试环境（web + db + phpmyadmin + redis）
docker compose -f compose-profiles.yaml --profile test up -d
docker compose ps

# 监控环境（web + db + prometheus + grafana）
docker compose -f compose-profiles.yaml --profile monitoring up -d
docker compose ps

# 多个 profiles 组合
docker compose -f compose-profiles.yaml --profile dev --profile monitoring up -d
docker compose ps
```

---

## 方法 3: 使用环境变量插值

### 步骤 1: 创建 .env 文件

创建 `.env.dev`：

```bash
APP_ENV=development
LOG_LEVEL=debug
DEBUG=true
DB_PASSWORD=devpass
DB_NAME=appdb
WEB_PORT=5000
```

创建 `.env.test`：

```bash
APP_ENV=test
LOG_LEVEL=info
DEBUG=false
DB_PASSWORD=testpass
DB_NAME=appdb_test
WEB_PORT=5001
```

创建 `.env.prod`：

```bash
APP_ENV=production
LOG_LEVEL=warning
DEBUG=false
DB_PASSWORD=StrongPassword123!
DB_NAME=appdb_prod
WEB_PORT=5000
```

### 步骤 2: 创建使用变量的配置

创建 `compose-env.yaml`：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
    ports:
      - "${WEB_PORT:-5000}:5000"
    environment:
      - APP_ENV=${APP_ENV:-development}
      - LOG_LEVEL=${LOG_LEVEL:-info}
      - DEBUG=${DEBUG:-false}
    restart: unless-stopped

  db:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD:?必须设置 DB_PASSWORD}
      MYSQL_DATABASE: ${DB_NAME:-appdb}
    volumes:
      - mysql_data:/var/lib/mysql
    restart: unless-stopped

volumes:
  mysql_data:
```

### 步骤 3: 使用不同环境的 .env 文件

```bash
# 开发环境
docker compose --env-file .env.dev -f compose-env.yaml up -d

# 测试环境
docker compose --env-file .env.test -f compose-env.yaml up -d

# 生产环境
docker compose --env-file .env.prod -f compose-env.yaml up -d

# 命令行覆盖单个变量
DB_PASSWORD=NewPassword123 docker compose --env-file .env.prod -f compose-env.yaml up -d
```

---

## 方法 4: 组合使用多种方法

### 创建完整的配置体系

创建 `compose.yaml`（基础配置）：

```yaml
services:
  web:
    build:
      context: .
      dockerfile: Dockerfile
    environment:
      - APP_ENV=${APP_ENV:-development}
      - LOG_LEVEL=${LOG_LEVEL:-info}
    restart: unless-stopped

  db:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD:-devpass}
      MYSQL_DATABASE: ${DB_NAME:-appdb}
    volumes:
      - mysql_data:/var/lib/mysql
    restart: unless-stopped

  redis:
    image: redis:7-alpine
    volumes:
      - redis_data:/data
    restart: unless-stopped

volumes:
  mysql_data:
  redis_data:
```

创建 `compose.override.yaml`（开发环境）：

```yaml
services:
  web:
    ports:
      - "5000:5000"
    volumes:
      - .:/app
      - /app/__pycache__
    environment:
      - APP_ENV=development
      - LOG_LEVEL=debug
      - DEBUG=true
    command: flask run --host=0.0.0.0 --reload

  db:
    ports:
      - "3306:3306"

  redis:
    ports:
      - "6379:6379"
```

创建 `compose.prod.yaml`（生产环境）：

```yaml
services:
  web:
    image: myapp:${APP_VERSION:-latest}
    environment:
      - APP_ENV=production
      - LOG_LEVEL=warning
      - DEBUG=false
    deploy:
      replicas: 2
      resources:
        limits:
          cpus: "0.5"
          memory: 512M

  db:
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_PASSWORD:?必须设置}
    deploy:
      resources:
        limits:
          cpus: "1.0"
          memory: 1G

  redis:
    deploy:
      resources:
        limits:
          cpus: "0.25"
          memory: 256M
```

创建 `compose.monitoring.yaml`（监控栈）：

```yaml
services:
  prometheus:
    image: prom/prometheus:latest
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    profiles:
      - monitoring

  grafana:
    image: grafana/grafana:latest
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=${GRAFANA_PASSWORD:-admin}
    volumes:
      - grafana_data:/var/lib/grafana
    profiles:
      - monitoring

volumes:
  prometheus_data:
  grafana_data:
```

### 使用组合配置

```bash
# 开发环境
docker compose up -d

# 生产环境
docker compose -f compose.yaml -f compose.prod.yaml up -d

# 生产环境 + 监控
docker compose -f compose.yaml -f compose.prod.yaml -f compose.monitoring.yaml --profile monitoring up -d
```

---

## 验证方法

### 1. 验证开发环境

```bash
# 启动开发环境
docker compose up -d

# 检查配置
docker compose config

# 验证热更新
curl http://localhost:5000/
# 应该看到 APP_ENV=development

# 修改 app.py，无需重启即可生效
```

### 2. 验证生产环境

```bash
# 启动生产环境
docker compose -f compose.yaml -f compose.prod.yaml up -d

# 检查配置
docker compose -f compose.yaml -f compose.prod.yaml config

# 验证环境变量
curl http://localhost:5000/
# 应该看到 APP_ENV=production
```

### 3. 验证 profiles

```bash
# 启动带 profiles 的环境
docker compose -f compose-profiles.yaml --profile dev up -d

# 检查哪些服务运行
docker compose ps
# 应该看到 web + db + phpmyadmin
```

### 4. 验证环境变量

```bash
# 使用不同的 .env 文件
docker compose --env-file .env.dev -f compose-env.yaml up -d
curl http://localhost:5000/
# 应该看到 APP_ENV=development

docker compose --env-file .env.prod -f compose-env.yaml up -d
curl http://localhost:5000/
# 应该看到 APP_ENV=production
```

---

## 思考题

1. **override 文件和 profiles 有什么区别？** 各自适用于什么场景？

2. **为什么生产环境不使用 `volumes: .:/app`？** 这样做的风险和好处是什么？

3. **`${VAR:-default}` 和 `${VAR:?error}` 有什么区别？** 在什么场景下使用哪个？

4. **如何管理敏感的环境变量（如数据库密码）？** 为什么不能将它们提交到 Git？

5. **`--env-file` 参数和 `.env` 文件有什么关系？** 它们的加载优先级是什么？

6. **如何为 CI/CD 流水线设计 Compose 配置？** 需要考虑哪些因素？

---

## 清理步骤

```bash
# 停止所有环境
docker compose down
docker compose -f compose.yaml -f compose.prod.yaml down
docker compose -f compose-profiles.yaml --profile dev down
docker compose -f compose-profiles.yaml --profile test down
docker compose -f compose-profiles.yaml --profile monitoring down

# 删除所有 volumes
docker compose down -v
docker compose -f compose-profiles.yaml down -v

# 删除实验目录（可选）
cd ~ && rm -rf ~/compose-multienv-lab
```

---

## 最佳实践总结

### 1. 环境配置策略

```
开发环境：
  - 使用 compose.override.yaml（自动加载）
  - 挂载源码，启用热更新
  - 暴露所有端口
  - 启用 DEBUG 模式

测试环境：
  - 使用独立的 compose.test.yaml
  - 使用测试数据库
  - 启用测试工具

生产环境：
  - 使用 -f 参数明确指定配置
  - 固定镜像版本
  - 配置资源限制
  - 禁用 DEBUG
  - 配置日志轮转
```

### 2. 变量管理

```bash
# .env 文件（不提交到 Git）
DB_PASSWORD=xxx
SECRET_KEY=xxx

# .env.example（提交到 Git，作为模板）
DB_PASSWORD=
SECRET_KEY=

# 命令行覆盖
VAR=value docker compose up -d
```

### 3. 配置组织

```
项目目录/
├── compose.yaml              # 基础配置
├── compose.override.yaml     # 开发环境（自动加载）
├── compose.prod.yaml         # 生产环境
├── compose.test.yaml         # 测试环境
├── compose.monitoring.yaml   # 监控栈
├── .env                      # 环境变量（不提交）
├── .env.example              # 环境变量模板（提交）
└── .gitignore                # 包含 .env
```

---

## 进阶挑战

1. 创建完整的 CI/CD 流水线，自动测试不同环境配置
2. 使用 Docker secrets 管理敏感信息
3. 配置多集群部署，使用不同的 Compose 配置
4. 实现配置版本控制和回滚机制
5. 使用 `docker compose convert` 将 Compose 配置转换为 Kubernetes 资源
