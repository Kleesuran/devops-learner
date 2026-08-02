# Module 14: 综合实战项目 - 全栈云原生部署流水线

> 预计学习时间：15 天（Day 76-90）

## 目录

- [项目概述](#项目概述)
- [架构设计](#架构设计)
- [技术要求清单](#技术要求清单)
- [分步实施指南](#分步实施指南)
- [交付物要求](#交付物要求)
- [评分标准](#评分标准)
- [简历与面试建议](#简历与面试建议)

---

## 项目概述

### 项目目标

构建一个**完整的云原生应用部署流水线**，从代码提交到生产部署全自动化。
这是整个学习路线的毕业项目，综合运用前 13 个模块的所有技能。

### 你将构建什么

```
代码提交 -> GitHub Actions CI
  -> 构建 Docker 镜像 -> 推送 ACR
  -> Terraform plan/apply（IaC）
  -> 部署到 ACK（K8s）
    -> 前端：Nginx + Vue/React SPA
    -> 后端：Python Flask API（2-3 个微服务）
    -> 数据库：RDS MySQL
    -> 缓存：Redis
  -> Ingress + ALB 暴露服务
  -> SLS 日志 + Prometheus 监控 + CloudMonitor 告警
  -> 钉钉 Webhook 告警通知
```

### 项目价值

- **面试杀手锏**：一个完整的端到端项目，胜过 10 个零散实验
- **技能整合**：将 Terraform、Ansible、K8s、CI/CD、监控、日志全部串联
- **真实场景**：模拟企业级 DevOps 工作流
- **可展示**：GitHub 仓库 + 架构图 + 截图，面试时直接展示

---

## 架构设计

### 整体架构图

```
┌──────────────────────────────────────────────────────────────────────┐
│                          整体架构                                    │
│                                                                      │
│  ┌──────────────────────────────────────────────────────────────┐   │
│  │                CI/CD Pipeline (GitHub Actions)                │   │
│  │                                                               │   │
│  │  ┌──────┐  ┌──────────┐  ┌──────────┐  ┌────────────────┐  │   │
│  │  │ Lint │─>│ Build    │─>│ Push ACR │─>│ Terraform +    │  │   │
│  │  │ Test │  │ Docker   │  │          │  │ K8s Rollout    │  │   │
│  │  └──────┘  └──────────┘  └──────────┘  └────────────────┘  │   │
│  └──────────────────────────────────────────────────────────────┘   │
│                                                                      │
│  ┌──────────────────────────────────────────────────────────────┐   │
│  │                阿里云 VPC (10.0.0.0/8)                        │   │
│  │                                                               │   │
│  │  ┌──────────────────────────────────────────────────────┐    │   │
│  │  │            ACK 集群 (Kubernetes)                       │    │   │
│  │  │                                                       │    │   │
│  │  │  ┌────────────┐  ┌────────────┐  ┌──────────────┐   │    │   │
│  │  │  │  Frontend  │  │  Auth Svc  │  │  Order Svc   │   │    │   │
│  │  │  │ (Nginx+Vue)│  │  (Flask)   │  │  (Flask)     │   │    │   │
│  │  │  └──────┬─────┘  └──────┬─────┘  └──────┬───────┘   │    │   │
│  │  │         └───────────────┼───────────────┘            │    │   │
│  │  │                    ┌────v─────┐                      │    │   │
│  │  │                    │ Ingress  │                      │    │   │
│  │  │                    │  (ALB)   │                      │    │   │
│  │  │                    └────┬─────┘                      │    │   │
│  │  └────────────────────────┼────────────────────────────┘    │   │
│  │                           │                                  │   │
│  │  ┌────────────────────────┼────────────────────────────┐    │   │
│  │  │  数据层                │                             │    │   │
│  │  │  ┌──────────────┐  ┌──v───────────┐                │    │   │
│  │  │  │  RDS MySQL   │  │   Redis      │                │    │   │
│  │  │  └──────────────┘  └──────────────┘                │    │   │
│  │  └─────────────────────────────────────────────────────┘    │   │
│  │                                                               │   │
│  │  ┌─────────────────────────────────────────────────────┐     │   │
│  │  │  监控层                                              │     │   │
│  │  │  ┌────────────┐  ┌──────────┐  ┌──────────────┐    │     │   │
│  │  │  │ Prometheus │  │ Grafana  │  │  SLS 日志     │    │     │   │
│  │  │  │  (ARMS)    │  │(Dashboard│  │              │    │     │   │
│  │  │  └──────┬─────┘  └──────────┘  └──────┬───────┘    │     │   │
│  │  │         │                              │            │     │   │
│  │  │         v                              v            │     │   │
│  │  │  ┌────────────────────────────────────────────┐    │     │   │
│  │  │  │  Alertmanager + CloudMonitor -> 钉钉通知   │    │     │   │
│  │  │  └────────────────────────────────────────────┘    │     │   │
│  │  └─────────────────────────────────────────────────────┘     │   │
│  └──────────────────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────────────────┘
```

### 网络拓扑

```
VPC: 10.0.0.0/8
├── Public Subnet: 10.1.0.0/16 (cn-hangzhou-a)
│   ├── ALB Ingress Controller
│   └── NAT Gateway
├── App Subnet: 10.2.0.0/16 (cn-hangzhou-a)
│   └── ACK Worker Nodes
├── Data Subnet: 10.3.0.0/16 (cn-hangzhou-a)
│   ├── RDS MySQL
│   └── Redis
└── Monitor Subnet: 10.4.0.0/16 (cn-hangzhou-a)
    └── Prometheus / Grafana
```

### 微服务设计

| 服务 | 技术栈 | 端口 | 说明 |
|------|--------|------|------|
| frontend | Nginx + Vue.js | 80 | 前端 SPA |
| auth-service | Python Flask | 5001 | 用户认证 |
| order-service | Python Flask | 5002 | 订单管理 |
| mysql | RDS MySQL 8.0 | 3306 | 关系数据库 |
| redis | Redis 6.x | 6379 | 缓存 |

---

## 技术要求清单

### 必须掌握的技能

| 模块 | 技能 | 在本项目中用到 |
|------|------|---------------|
| Module 05 | Docker 容器化 | 构建微服务镜像 |
| Module 07 | GitHub Actions | CI/CD 流水线 |
| Module 08 | Kubernetes | 部署和管理微服务 |
| Module 09 | 阿里云 ACK | K8s 集群管理 |
| Module 10 | Terraform | 基础设施即代码 |
| Module 11 | Ansible | 服务器初始化配置 |
| Module 12 | Prometheus + Grafana | 监控和告警 |
| Module 13 | SLS / ELK | 日志采集和分析 |

### 阿里云资源清单

| 资源 | 规格 | 预估月费用 |
|------|------|-----------|
| ACK 托管版 | 3 Worker (ecs.g6.large) | ~600 元 |
| RDS MySQL | 1 核 2GB 基础版 | ~150 元 |
| Redis | 1GB 标准版 | ~80 元 |
| ALB | 按量付费 | ~50 元 |
| ACR | 个人版 | 0 元 |
| SLS | 按量 | ~30 元 |
| NAT Gateway | 小型 | ~100 元 |
| **合计** | | **~1010 元/月** |

> 提示：使用按量付费，用完即释放。学习期间预计总费用 200-500 元。

---

## 分步实施指南

### Day 76-77: 项目初始化与应用开发

#### Day 76: 项目结构与应用代码

**任务**：创建项目仓库，编写微服务代码

```
devops-capstone/
├── .github/workflows/
│   ├── ci.yml
│   └── deploy.yml
├── apps/
│   ├── frontend/
│   │   ├── Dockerfile
│   │   ├── nginx.conf
│   │   └── public/index.html
│   ├── auth-service/
│   │   ├── app.py
│   │   ├── requirements.txt
│   │   └── Dockerfile
│   └── order-service/
│       ├── app.py
│       ├── requirements.txt
│       └── Dockerfile
├── k8s/
│   ├── base/
│   │   ├── frontend/
│   │   ├── auth-service/
│   │   ├── order-service/
│   │   └── ingress/
│   └── overlays/
│       ├── dev/
│       └── prod/
├── terraform/
│   ├── modules/
│   │   ├── vpc/
│   │   ├── ack/
│   │   └── rds/
│   └── environments/
│       ├── dev/
│       └── prod/
├── ansible/
│   ├── inventory/
│   └── roles/
├── monitoring/
│   ├── prometheus/rules/
│   ├── grafana/dashboards/
│   └── alertmanager/
├── docs/
│   └── post-mortem-template.md
├── Makefile
└── README.md
```

**Auth Service 示例**：

```python
# apps/auth-service/app.py
import os, json, logging, socket
from datetime import datetime
from flask import Flask, jsonify, request

app = Flask(__name__)

logging.basicConfig(
    level=logging.INFO,
    format='{"timestamp":"%(asctime)s","level":"%(levelname)s",'
           '"service":"auth-service","message":"%(message)s",'
           '"hostname":"' + socket.gethostname() + '"}'
)
logger = logging.getLogger(__name__)

@app.route('/health')
def health():
    logger.info("Health check requested")
    return jsonify({
        "status": "healthy",
        "service": "auth-service",
        "hostname": socket.gethostname(),
        "timestamp": datetime.utcnow().isoformat()
    })

@app.route('/auth/login', methods=['POST'])
def login():
    data = request.get_json()
    username = data.get('username', '')
    logger.info("Login attempt", extra={"username": username})
    if username:
        return jsonify({"token": "demo-token-12345", "user": username})
    return jsonify({"error": "Invalid credentials"}), 401

if __name__ == '__main__':
    port = int(os.environ.get('PORT', 5001))
    app.run(host='0.0.0.0', port=port)
```

```
# apps/auth-service/requirements.txt
flask==3.0.0
gunicorn==21.2.0
```

**Order Service** 类似结构，增加 MySQL 和 Redis 连接。

#### Day 77: Docker 化应用

```dockerfile
# apps/auth-service/Dockerfile
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
EXPOSE 5001
CMD ["gunicorn", "--bind", "0.0.0.0:5001", "--workers", "2", "app:app"]
```

```nginx
# apps/frontend/nginx.conf
server {
    listen 80;
    server_name _;
    root /usr/share/nginx/html;

    location / {
        try_files $uri $uri/ /index.html;
    }

    location /api/auth/ {
        proxy_pass http://auth-service:5001/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }

    location /api/orders/ {
        proxy_pass http://order-service:5002/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }

    location /health {
        return 200 'OK';
        add_header Content-Type text/plain;
    }
}
```

---

### Day 78-80: Terraform 基础设施

#### Day 78: VPC 和 ACK 模块

```hcl
# terraform/modules/vpc/main.tf
variable "environment" { type = string }
variable "vpc_cidr" { type = string; default = "10.0.0.0/8" }

resource "alicloud_vpc" "main" {
  vpc_name   = "${var.environment}-vpc"
  cidr_block = var.vpc_cidr
}

resource "alicloud_vswitch" "app" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.2.0.0/16"
  zone_id      = "cn-hangzhou-a"
  vswitch_name = "${var.environment}-app"
}

resource "alicloud_vswitch" "data" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.3.0.0/16"
  zone_id      = "cn-hangzhou-a"
  vswitch_name = "${var.environment}-data"
}

output "vpc_id" { value = alicloud_vpc.main.id }
output "vswitch_app_id" { value = alicloud_vswitch.app.id }
output "vswitch_data_id" { value = alicloud_vswitch.data.id }
```

```hcl
# terraform/modules/ack/main.tf
variable "environment" { type = string }
variable "vswitch_id" { type = string }
variable "worker_count" { type = number; default = 3 }

resource "alicloud_cs_managed_kubernetes" "main" {
  name                 = "${var.environment}-ack"
  cluster_spec         = "ack.pro.small"
  worker_number        = var.worker_count
  worker_instance_types = ["ecs.g6.large"]
  pod_vswitch_ids      = [var.vswitch_id]
  new_nat_gateway      = false
}

output "cluster_id" { value = alicloud_cs_managed_kubernetes.main.id }
```

#### Day 79: RDS 和 Redis 模块

```hcl
# terraform/modules/rds/main.tf
variable "environment" { type = string }
variable "vswitch_id" { type = string }
variable "db_password" { type = string; sensitive = true }

resource "alicloud_db_instance" "mysql" {
  engine           = "MySQL"
  engine_version   = "8.0"
  instance_type    = "mysql.n1.micro.1"
  instance_storage = 20
  instance_name    = "${var.environment}-mysql"
  vswitch_id       = var.vswitch_id
  security_ips     = ["10.0.0.0/8"]
}

resource "alicloud_db_instance" "redis" {
  db_instance_name = "${var.environment}-redis"
  capacity         = 1024
  instance_class   = "redis.master.small.default"
  engine_version   = "6.0"
  vswitch_id       = var.vswitch_id
  security_ips     = ["10.0.0.0/8"]
  password         = var.db_password
}

output "mysql_connection_string" { value = alicloud_db_instance.mysql.connection_string }
output "redis_connection_string" { value = alicloud_db_instance.redis.connection_domain }
```

#### Day 80: 环境配置与远程 State

```hcl
# terraform/environments/dev/main.tf
module "vpc" {
  source      = "../../modules/vpc"
  environment = "dev"
}

module "ack" {
  source       = "../../modules/ack"
  environment  = "dev"
  vswitch_id   = module.vpc.vswitch_app_id
  worker_count = 2
}

module "rds" {
  source      = "../../modules/rds"
  environment = "dev"
  vswitch_id  = module.vpc.vswitch_data_id
  db_password = var.db_password
}

# backend.tf
terraform {
  backend "oss" {
    bucket  = "terraform-state-devops-demo"
    key     = "dev/terraform.tfstate"
    region  = "cn-hangzhou"
    encrypt = true
  }
}
```

```bash
cd terraform/environments/dev
terraform init
terraform plan
terraform apply
```

---

### Day 81-82: Kubernetes 部署

#### Day 81: K8s 清单编写

```yaml
# k8s/base/auth-service/deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: auth-service
  labels:
    app: auth-service
spec:
  replicas: 2
  selector:
    matchLabels:
      app: auth-service
  template:
    metadata:
      labels:
        app: auth-service
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "5001"
    spec:
      containers:
        - name: auth-service
          image: registry.cn-hangzhou.aliyuncs.com/devops-demo/auth-service:latest
          ports:
            - containerPort: 5001
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "256Mi"
          readinessProbe:
            httpGet:
              path: /health
              port: 5001
            initialDelaySeconds: 5
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health
              port: 5001
            initialDelaySeconds: 15
            periodSeconds: 20
---
apiVersion: v1
kind: Service
metadata:
  name: auth-service
spec:
  selector:
    app: auth-service
  ports:
    - port: 5001
      targetPort: 5001
  type: ClusterIP
```

```yaml
# k8s/base/ingress/ingress.yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: main-ingress
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/address-type: internet
spec:
  rules:
    - http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: frontend
                port:
                  number: 80
          - path: /api/auth
            pathType: Prefix
            backend:
              service:
                name: auth-service
                port:
                  number: 5001
          - path: /api/orders
            pathType: Prefix
            backend:
              service:
                name: order-service
                port:
                  number: 5002
```

#### Day 82: Kustomize 环境覆盖

```yaml
# k8s/overlays/dev/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: dev
resources:
  - ../../base
patches:
  - target:
      kind: Deployment
    patch: |
      - op: replace
        path: /spec/replicas
        value: 1
```

```yaml
# k8s/overlays/prod/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: prod
resources:
  - ../../base
patches:
  - target:
      kind: Deployment
      name: auth-service
    patch: |
      - op: replace
        path: /spec/replicas
        value: 3
```

---

### Day 83-84: CI/CD 流水线

#### Day 83: GitHub Actions CI

```yaml
# .github/workflows/ci.yml
name: CI Pipeline

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

env:
  ACR_REGISTRY: registry.cn-hangzhou.aliyuncs.com
  ACR_NAMESPACE: devops-demo

jobs:
  lint-and-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v4
        with:
          python-version: '3.11'
      - name: Lint
        run: |
          pip install flake8
          flake8 apps/ --max-line-length=120

  build-and-push:
    needs: lint-and-test
    runs-on: ubuntu-latest
    if: github.event_name == 'push'
    strategy:
      matrix:
        service: [frontend, auth-service, order-service]
    steps:
      - uses: actions/checkout@v4
      - uses: docker/login-action@v3
        with:
          registry: ${{ env.ACR_REGISTRY }}
          username: ${{ secrets.ACR_USERNAME }}
          password: ${{ secrets.ACR_PASSWORD }}
      - uses: docker/build-push-action@v5
        with:
          context: apps/${{ matrix.service }}
          push: true
          tags: |
            ${{ env.ACR_REGISTRY }}/${{ env.ACR_NAMESPACE }}/${{ matrix.service }}:${{ github.sha }}
            ${{ env.ACR_REGISTRY }}/${{ env.ACR_NAMESPACE }}/${{ matrix.service }}:latest

  deploy-dev:
    needs: build-and-push
    runs-on: ubuntu-latest
    if: github.ref == 'refs/heads/develop'
    environment: dev
    steps:
      - uses: actions/checkout@v4
      - name: Configure kubectl
        run: echo "${{ secrets.KUBE_CONFIG }}" | base64 -d > $HOME/.kube/config
      - name: Deploy
        run: |
          kubectl apply -k k8s/overlays/dev
          kubectl set image deployment/auth-service auth-service=${{ env.ACR_REGISTRY }}/${{ env.ACR_NAMESPACE }}/auth-service:${{ github.sha }} -n dev
      - name: Verify
        run: kubectl rollout status deployment/auth-service -n dev --timeout=300s

  deploy-prod:
    needs: build-and-push
    runs-on: ubuntu-latest
    if: github.ref == 'refs/heads/main'
    environment: prod
    steps:
      - uses: actions/checkout@v4
      - name: Configure kubectl
        run: echo "${{ secrets.KUBE_CONFIG }}" | base64 -d > $HOME/.kube/config
      - name: Deploy
        run: |
          kubectl apply -k k8s/overlays/prod
      - name: Verify
        run: kubectl rollout status deployment/auth-service -n prod --timeout=300s
      - name: Notify DingTalk
        if: success()
        run: |
          curl -s -H "Content-Type: application/json" \
            -d '{"msgtype":"markdown","markdown":{"title":"部署成功","text":"## 生产部署成功\n\n版本: ${{ github.sha }}"}}' \
            "${{ secrets.DINGTALK_WEBHOOK }}"
```

#### Day 84: Terraform 部署集成

```yaml
# .github/workflows/deploy.yml
name: Infrastructure Deploy

on:
  push:
    branches: [main]
    paths:
      - 'terraform/**'

jobs:
  terraform:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - name: Terraform Init
        run: terraform init
        working-directory: terraform/environments/dev
        env:
          ALICLOUD_ACCESS_KEY: ${{ secrets.ALICLOUD_ACCESS_KEY }}
          ALICLOUD_SECRET_KEY: ${{ secrets.ALICLOUD_SECRET_KEY }}
      - name: Terraform Plan
        run: terraform plan -out=tfplan
        working-directory: terraform/environments/dev
      - name: Terraform Apply
        run: terraform apply -auto-approve tfplan
        working-directory: terraform/environments/dev
```

---

### Day 85-86: 监控与日志

#### Day 85: Prometheus + Grafana

```bash
helm install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  --set grafana.adminPassword=admin123 \
  --set grafana.service.type=LoadBalancer \
  --set prometheus.prometheusSpec.retention=30d
```

```yaml
# monitoring/prometheus/rules/app-rules.yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: app-alerts
  namespace: monitoring
spec:
  groups:
    - name: app-health
      rules:
        - alert: HighErrorRate
          expr: |
            sum(rate(http_requests_total{status=~"5.."}[5m])) by (service)
            / sum(rate(http_requests_total[5m])) by (service) > 0.05
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "服务 {{ $labels.service }} 错误率过高"

        - alert: PodCrashLooping
          expr: rate(kube_pod_container_status_restarts_total[15m]) * 300 > 0
          for: 5m
          labels:
            severity: critical
          annotations:
            summary: "Pod {{ $labels.pod }} 频繁重启"

        - alert: HighMemoryUsage
          expr: |
            sum(container_memory_working_set_bytes{namespace="prod"}) by (pod)
            / sum(kube_pod_container_resource_limits{resource="memory"}) by (pod) > 0.9
          for: 5m
          labels:
            severity: warning
```

#### Day 86: SLS 日志配置

```yaml
apiVersion: log.alibabacloud.com/v1alpha1
kind: AliyunLogConfig
metadata:
  name: container-stdout
  namespace: kube-system
spec:
  project: devops-capstone
  logstore: container-logs
  logtailConfig:
    inputType: plugin
    configName: stdout-collect
    inputDetail:
      plugin:
        inputs:
          - type: service_docker_stdout
            detail:
              Stdout: true
              Stderr: true
```

```sql
-- SLS 查询示例

-- 统计各服务错误数量
* AND level:ERROR | SELECT service, count(*) as cnt GROUP BY service ORDER BY cnt DESC

-- 错误率统计
* | SELECT date_format(__time__ - __time__ % 60, '%H:%i') as minute,
    round(sum(CASE WHEN level = 'ERROR' THEN 1 ELSE 0 END) * 100.0 / count(*), 2) as error_rate
  GROUP BY minute ORDER BY minute
```

---

### Day 87-88: 告警与通知

#### Day 87: Alertmanager + 钉钉

```yaml
# Alertmanager 配置
global:
  resolve_timeout: 5m

route:
  group_by: ['alertname', 'namespace']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  receiver: 'dingtalk'
  routes:
    - match:
        severity: critical
      receiver: 'dingtalk-critical'

receivers:
  - name: 'dingtalk'
    webhook_configs:
      - url: 'http://prometheus-webhook-dingtalk:5001/'
        send_resolved: true
  - name: 'dingtalk-critical'
    webhook_configs:
      - url: 'http://prometheus-webhook-dingtalk:5001/'
        send_resolved: true

inhibit_rules:
  - source_match:
      severity: 'critical'
    target_match:
      severity: 'warning'
    equal: ['alertname']
```

#### Day 88: CloudMonitor 告警

```bash
# 配置 ECS 节点告警
aliyun cms PutResourceMetricRule \
  --RuleName "ACK-Node-CPU-High" \
  --Namespace acs_ecs_dashboard \
  --MetricName CPUUtilization \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 80 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team"

# 配置 RDS 告警
aliyun cms PutResourceMetricRule \
  --RuleName "RDS-CPU-High" \
  --Namespace acs_rds_dashboard \
  --MetricName CpuUsage \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 80 \
  --Statistics Average \
  --Period 300 \
  --ContactGroups "devops-team"
```

---

### Day 89-90: 完善与文档

#### Day 89: 故障演练与复盘

**故障演练清单**：

```bash
# 1. 杀掉一个 Pod，观察自愈
kubectl delete pod -l app=auth-service -n prod

# 2. 模拟高 CPU
kubectl exec -it <pod> -- stress -c 2 --timeout 60

# 3. 模拟数据库连接失败
# 修改 Secret 中的 DB 密码为错误值

# 4. 模拟镜像拉取失败
kubectl set image deployment/auth-service auth-service=invalid:tag -n prod
```

**Post-Mortem 模板**：

```markdown
# 故障复盘报告

## 基本信息
- **故障时间**：2024-01-15 14:30 - 15:00 (30 分钟)
- **影响范围**：order-service 无法创建订单
- **严重程度**：P2

## 时间线
| 时间 | 事件 |
|------|------|
| 14:30 | 钉钉告警：order-service 错误率 > 5% |
| 14:32 | 开始排查，查看 Grafana Dashboard |
| 14:35 | 查看 SLS 日志，发现数据库连接超时 |
| 14:40 | 检查 RDS 控制台，发现连接数打满 |
| 14:45 | 定位原因：慢查询导致连接堆积 |
| 14:50 | 杀掉慢查询，恢复服务 |
| 15:00 | 确认服务恢复正常 |

## 根因分析
- **直接原因**：一条缺少索引的 SQL 查询导致全表扫描
- **根本原因**：代码审查时未发现缺少索引

## 改进措施
| 措施 | 负责人 | 截止日期 |
|------|--------|----------|
| 添加缺失索引 | [名字] | 2024-01-16 |
| CI 增加 SQL 审查 | [名字] | 2024-01-20 |
```

#### Day 90: 成本分析与文档完善

```markdown
# 成本分析报告

## 资源清单与费用

| 资源 | 规格 | 运行时间 | 费用 |
|------|------|----------|------|
| ACK Worker x3 | ecs.g6.large (2C8G) | 15 天 | ~450 元 |
| RDS MySQL | 1C2G 基础版 | 15 天 | ~75 元 |
| Redis | 1GB 标准版 | 15 天 | ~40 元 |
| ALB | 按量 | 15 天 | ~25 元 |
| NAT Gateway | 小型 | 15 天 | ~50 元 |
| SLS | 按量 | 15 天 | ~15 元 |
| **合计** | | | **~655 元** |

## 优化建议
1. 非工作时间缩容 ACK Worker 节点（3->1）
2. RDS 使用 Serverless 版本
3. 使用抢占式实例降低计算成本
```

---

## 交付物要求

### 必须交付

1. **完整 GitHub 仓库**
   - 清晰的目录结构
   - README.md 包含架构图、部署说明
   - .gitignore 正确配置

2. **Terraform 模块**
   - `terraform/modules/vpc/` - VPC 网络
   - `terraform/modules/ack/` - K8s 集群
   - `terraform/modules/rds/` - 数据库
   - 至少 2 个环境（dev/prod）

3. **GitHub Actions 工作流**
   - CI：lint + test + build + push
   - CD：deploy to dev/prod
   - 至少包含 Terraform plan/apply 步骤

4. **Kubernetes 部署清单**
   - 所有微服务的 Deployment + Service
   - Ingress 配置
   - Secrets 管理
   - Kustomize 环境覆盖

5. **Grafana Dashboard 截图**
   - 应用概览 Dashboard
   - 包含请求率、错误率、延迟
   - Pod 资源使用情况

6. **故障复盘文档**
   - 至少 1 次故障演练
   - 完整的 Post-Mortem 报告
   - 改进措施

7. **成本分析报告**
   - 资源清单与费用明细
   - 优化建议

### 加分项

- Ansible Playbook 初始化 Worker 节点
- 自定义 Prometheus Exporter
- SLS 告警规则 + 钉钉通知
- 蓝绿/金丝雀部署策略
- HPA 自动伸缩配置

---

## 评分标准

| 维度 | 权重 | 评分标准 |
|------|------|----------|
| **基础设施 (Terraform)** | 20% | 模块化设计、远程 State、多环境 |
| **CI/CD 流水线** | 20% | 自动化程度、测试集成、部署策略 |
| **Kubernetes 部署** | 20% | 清单质量、资源限制、探针、Secrets |
| **监控与告警** | 15% | Prometheus + Grafana、告警规则 |
| **日志体系** | 10% | SLS 或 ELK、结构化日志、查询分析 |
| **文档与复盘** | 10% | README 质量、Post-Mortem、成本分析 |
| **代码质量** | 5% | 命名规范、注释、目录结构 |

### 评分等级

- **A (90-100)**：所有交付物完整，架构合理，有加分项
- **B (80-89)**：主要交付物完整，基本功能正常
- **C (70-79)**：核心功能完成，部分模块不完整
- **D (60-69)**：基本框架搭建，缺少关键实现
- **F (<60)**：未完成核心交付物

---

## 简历与面试建议

### 简历描述模板

```
## 项目经历

### 全栈云原生部署流水线 | 个人项目

技术栈：Terraform, Kubernetes (ACK), GitHub Actions, Docker,
        Prometheus, Grafana, SLS, Python Flask

- 设计并实现了完整的云原生 CI/CD 流水线，覆盖从代码提交到生产部署的全流程自动化
- 使用 Terraform 管理阿里云基础设施（VPC, ACK, RDS, Redis），实现 IaC 和远程 State 管理
- 基于 GitHub Actions 构建 CI/CD 流水线，包含代码检查、测试、镜像构建、自动部署
- 在 ACK 上部署 3 个微服务（前端 + 2 个后端），使用 Kustomize 管理多环境配置
- 搭建 Prometheus + Grafana 监控体系，配置 10+ 告警规则，集成钉钉 Webhook 通知
- 使用阿里云 SLS 实现日志采集和分析，编写 SQL 分析查询和告警规则
```

### 面试常见问题准备

**Q1: 请描述你的 CI/CD 流水线**

> 我的流水线分为 4 个阶段：
> 1. **代码检查**：flake8 检查 Python 代码规范
> 2. **构建推送**：Docker 构建镜像并推送到 ACR，使用 Git SHA 作为标签
> 3. **基础设施**：Terraform plan 预览变更（PR 阶段），apply 应用变更（合并后）
> 4. **应用部署**：kubectl apply 部署到 ACK，rollout status 验证部署成功
>
> 不同环境使用不同分支：develop 部署到 dev，main 部署到 prod。

**Q2: Terraform State 如何管理？**

> 使用阿里云 OSS 作为远程 State 后端，开启版本控制防止误删。
> State 文件按环境隔离（dev/terraform.tfstate, prod/terraform.tfstate）。

**Q3: 你的监控告警策略是什么？**

> 分三个层次：
> 1. **基础设施层**：CloudMonitor 监控 ECS、RDS、Redis 的基础指标
> 2. **K8s 层**：Prometheus 监控 Pod、Container、Node 的资源和状态
> 3. **应用层**：自定义告警规则监控错误率、延迟、可用性
>
> 告警分级：critical 立即通知，warning 5 分钟内确认。所有告警发送到钉钉群。

**Q4: 遇到过什么线上问题？怎么解决的？**

> （结合 Post-Mortem 文档回答，展示排查思路和系统性思维）

### 面试展示技巧

1. **画图**：面试时主动画架构图，展示全局理解
2. **数据**：用数据说话（"错误率从 5% 降到 0.1%"）
3. **对比**：说明技术选型的理由（"为什么选 Terraform 而不是 Pulumi"）
4. **深度**：准备 1-2 个技术难点的深入讲解
5. **成长**：展示学习过程和踩坑经验

---

## 总结

这个综合实战项目是整个 90 天学习路线的集大成之作。完成这个项目后，你将拥有：

- 一个可以展示给面试官的完整 DevOps 项目
- 将零散知识串联成系统能力的经验
- 真实云环境下的实操经验
- 故障排查和复盘的方法论

**关键提醒**：
- 不要追求完美，先跑通再优化
- 每天记录遇到的问题与解决方案
- 及时提交代码，保持 Git 提交历史
- 控制成本，用完及时释放资源
- 重视文档，好的文档是项目的一半

---

## 下一步

- 自测清单 -> [checkpoint.md](checkpoint.md)
- 恭喜你完成了全部 90 天的学习！
