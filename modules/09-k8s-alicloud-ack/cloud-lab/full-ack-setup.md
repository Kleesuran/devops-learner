# Cloud Lab：完整 ACK 环境搭建

> 预计用时：120 分钟 | 预计费用：约 10-20 元/天（按量付费）

## 实验目标

- 从零开始使用 Terraform 创建完整的 ACK 运行环境
- 创建 VPC、vSwitch、ACK Serverless 集群、ACR 镜像仓库
- 配置 SLS 日志采集、ALB Ingress Controller
- 部署一个完整的应用栈（Web + API + 中间件）并验证端到端连通性
- 掌握生产级 ACK 环境的资源规划和安全配置

---

## 前置条件

1. 阿里云账号已开通以下服务：
   - 容器服务 ACK
   - 容器镜像服务 ACR
   - 日志服务 SLS
   - 专有网络 VPC
   - 负载均衡 ALB
2. 已安装并配置 `aliyun` CLI 或 Terraform
3. 本地已安装 `kubectl` 和 `helm`
4. 建议已完成 Module 10（Terraform）的学习

---

## 详细步骤

### 阶段一：基础设施（VPC + 网络）

#### 1.1 定义 Terraform 变量

创建目录并初始化 Terraform 项目：

```bash
mkdir -p ~/ack-full-setup && cd ~/ack-full-setup
```

创建 `variables.tf`：

```hcl
variable "region" {
  description = "阿里云地域"
  type        = string
  default     = "cn-hangzhou"
}

variable "project_name" {
  description = "项目名称，用于资源命名"
  type        = string
  default     = "devops-learner"
}

variable "environment" {
  description = "环境标识"
  type        = string
  default     = "lab"
}

variable "vpc_cidr" {
  description = "VPC CIDR 网段"
  type        = string
  default     = "10.0.0.0/8"
}

variable "vswitch_cidr" {
  description = "vSwitch CIDR 网段"
  type        = string
  default     = "10.0.1.0/24"
}

variable "service_cidr" {
  description = "K8s Service CIDR（不能与 VPC 冲突）"
  type        = string
  default     = "172.21.0.0/20"
}

variable "acr_username" {
  description = "ACR 登录用户名"
  type        = string
  sensitive   = true
}

variable "acr_password" {
  description = "ACR 登录密码"
  type        = string
  sensitive   = true
}
```

#### 1.2 创建 VPC 和 vSwitch

创建 `main.tf`：

```hcl
terraform {
  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = ">= 1.220.0"
    }
  }
}

provider "alicloud" {
  region = var.region
}

# ============ VPC ============
resource "alicloud_vpc" "main" {
  vpc_name   = "${var.project_name}-${var.environment}-vpc"
  cidr_block = var.vpc_cidr

  tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

# ============ vSwitch ============
# 查询可用区
data "alicloud_zones" "default" {
  available_resource_creation = "VSwitch"
}

resource "alicloud_vswitch" "main" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = var.vswitch_cidr
  zone_id      = data.alicloud_zones.default.zones[0].id
  vswitch_name = "${var.project_name}-${var.environment}-vsw"

  tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

# 第二个可用区的 vSwitch（ALB 需要至少 2 个可用区）
resource "alicloud_vswitch" "secondary" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.0.2.0/24"
  zone_id      = data.alicloud_zones.default.zones[1].id
  vswitch_name = "${var.project_name}-${var.environment}-vsw-2"

  tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}
```

#### 1.3 创建安全组

```hcl
# ============ 安全组 ============
resource "alicloud_security_group" "main" {
  name        = "${var.project_name}-${var.environment}-sg"
  vpc_id      = alicloud_vpc.main.id
  description = "Security group for ACK Serverless cluster"

  tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

# 允许内部通信
resource "alicloud_security_group_rule" "allow_internal" {
  type              = "ingress"
  ip_protocol       = "all"
  nic_type          = "intranet"
  policy            = "accept"
  port_range        = "-1/-1"
  security_group_id = alicloud_security_group.main.id
  cidr_ip           = var.vpc_cidr
  description       = "Allow internal VPC traffic"
}
```

### 阶段二：ACK Serverless 集群

#### 2.1 创建 SLS Project（日志服务）

```hcl
# ============ SLS 日志服务 ============
resource "alicloud_log_project" "ack" {
  project_name = "${var.project_name}-${var.environment}-log"
  description  = "Log project for ACK cluster"
}
```

#### 2.2 创建 ACK Serverless 集群

```hcl
# ============ ACK Serverless 集群 ============
resource "alicloud_cs_serverless_kubernetes" "main" {
  name                 = "${var.project_name}-${var.environment}"
  vpc_id               = alicloud_vpc.main.id
  vswitch_ids          = [alicloud_vswitch.main.id]
  service_cidr         = var.service_cidr
  new_nat_gateway      = true
  sls_internet_enabled = true

  # 启用 SLS 日志采集
  logging_type = "SLS"
  sls_project_name = alicloud_log_project.ack.project_name

  # 启用自动创建 ALB Ingress Controller
  # ACK Serverless 默认集成 ALB Ingress

  tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }

  depends_on = [
    alicloud_vswitch.main,
    alicloud_vswitch.secondary,
    alicloud_security_group.main,
  ]
}
```

#### 2.3 输出关键信息

创建 `outputs.tf`：

```hcl
output "vpc_id" {
  value = alicloud_vpc.main.id
}

output "vswitch_ids" {
  value = [alicloud_vswitch.main.id, alicloud_vswitch.secondary.id]
}

output "cluster_id" {
  value = alicloud_cs_serverless_kubernetes.main.id
}

output "cluster_name" {
  value = alicloud_cs_serverless_kubernetes.main.name
}

output "sls_project" {
  value = alicloud_log_project.ack.project_name
}

output "kubeconfig_command" {
  value = "aliyun cs DescribeClusterUserKubeconfig --ClusterId ${alicloud_cs_serverless_kubernetes.main.id}"
}
```

#### 2.4 执行 Terraform

```bash
# 初始化
terraform init

# 预览变更
terraform plan \
  -var="acr_username=<你的ACR用户名>" \
  -var="acr_password=<你的ACR密码>"

# 创建资源（约 10-15 分钟）
terraform apply \
  -var="acr_username=<你的ACR用户名>" \
  -var="acr_password=<你的ACR密码>" \
  -auto-approve
```

#### 2.5 配置 kubectl 连接

```bash
# 获取 kubeconfig
aliyun cs DescribeClusterUserKubeconfig \
  --ClusterId $(terraform output -raw cluster_id) \
  --TemporaryDurationMinutes 43200 \
  | jq -r '.config' > ~/.kube/ack-lab-config

# 设置 KUBECONFIG
export KUBECONFIG=~/.kube/ack-lab-config

# 验证连接
kubectl cluster-info
kubectl get namespaces
```

### 阶段三：ACR 镜像仓库

#### 3.1 创建 ACR 命名空间和镜像仓库

```bash
# 使用 aliyun CLI 创建 ACR 企业版实例的命名空间
# 如果使用个人版 ACR（免费），在控制台操作或使用 API

# 创建命名空间
aliyun cr CreateNamespace --InstanceId <acr-instance-id> --NamespaceName devops-learner

# 创建镜像仓库
aliyun cr CreateRepository \
  --InstanceId <acr-instance-id> \
  --RepoNamespaceName devops-learner \
  --RepoName webapp \
  --RepoType PUBLIC \
  --Summary "Web application image"
```

> **提示**：如果使用 ACR 个人版（免费），可以直接在控制台创建命名空间和镜像仓库，或使用 Docker 直接推送。

#### 3.2 构建并推送测试镜像

```bash
# 获取 ACR 登录地址（以杭州为例）
ACR_REGISTRY="registry.cn-hangzhou.aliyuncs.com"

# 登录 ACR
docker login --username=<阿里云账号> $ACR_REGISTRY

# 创建测试应用
mkdir -p ~/test-app && cd ~/test-app

cat > Dockerfile << 'EOF'
FROM nginx:1.25-alpine
RUN echo '<!DOCTYPE html><html><body>' > /usr/share/nginx/html/index.html && \
    echo '<h1>ACK Full Stack Demo</h1>' >> /usr/share/nginx/html/index.html && \
    echo '<p>Deployed on ACK Serverless</p>' >> /usr/share/nginx/html/index.html && \
    echo '</body></html>' >> /usr/share/nginx/html/index.html

# 健康检查端点
RUN mkdir -p /usr/share/nginx/html/health && \
    echo 'OK' > /usr/share/nginx/html/health/index.html

EXPOSE 80
EOF

# 构建并推送
docker build -t $ACR_REGISTRY/devops-learner/webapp:v1 .
docker push $ACR_REGISTRY/devops-learner/webapp:v1
```

#### 3.3 配置 ACK 免密拉取

```bash
# 在 ACK 控制台配置免密拉取
# 容器服务 → 集群 → 实例 → 免密拉取 → 开启

# 或通过 kubectl 手动创建 Secret
kubectl create secret docker-registry acr-credential \
  --docker-server=$ACR_REGISTRY \
  --docker-username=<用户名> \
  --docker-password=<密码> \
  -n default
```

### 阶段四：部署完整应用栈

#### 4.1 创建应用 Namespace

```bash
kubectl create namespace app-stack
```

#### 4.2 部署 MySQL（使用 Helm）

```bash
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

helm install mysql bitnami/mysql \
  --namespace app-stack \
  --set auth.rootPassword="RootPass2024!" \
  --set auth.database=appdb \
  --set auth.username=appuser \
  --set auth.password="AppPass2024!" \
  --set primary.resources.requests.cpu=250m \
  --set primary.resources.requests.memory=512Mi \
  --set primary.resources.limits.cpu=500m \
  --set primary.resources.limits.memory=1Gi \
  --set primary.persistence.storageClass=alicloud-disk-essd \
  --set primary.persistence.size=20Gi \
  --wait --timeout 5m
```

#### 4.3 部署 Redis（使用 Helm）

```bash
helm install redis bitnami/redis \
  --namespace app-stack \
  --set auth.password="RedisPass2024!" \
  --set master.resources.requests.cpu=100m \
  --set master.resources.requests.memory=128Mi \
  --set master.resources.limits.cpu=250m \
  --set master.resources.limits.memory=256Mi \
  --set master.persistence.storageClass=alicloud-disk-essd \
  --set master.persistence.size=10Gi \
  --wait --timeout 5m
```

#### 4.4 部署 Web 应用

创建 `webapp-deploy.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: app-stack
spec:
  replicas: 2
  selector:
    matchLabels:
      app: webapp
  template:
    metadata:
      labels:
        app: webapp
    spec:
      containers:
      - name: webapp
        image: registry.cn-hangzhou.aliyuncs.com/devops-learner/webapp:v1
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: 100m
            memory: 128Mi
          limits:
            cpu: 200m
            memory: 256Mi
        livenessProbe:
          httpGet:
            path: /health
            port: 80
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /health
            port: 80
          periodSeconds: 5
        env:
        - name: DB_HOST
          value: "mysql.app-stack.svc.cluster.local"
        - name: DB_PORT
          value: "3306"
        - name: REDIS_HOST
          value: "redis-master.app-stack.svc.cluster.local"
        - name: REDIS_PORT
          value: "6379"
---
apiVersion: v1
kind: Service
metadata:
  name: webapp
  namespace: app-stack
spec:
  selector:
    app: webapp
  ports:
  - port: 80
    targetPort: 80
  type: ClusterIP
```

```bash
kubectl apply -f webapp-deploy.yaml
```

#### 4.5 配置 ALB Ingress

创建 `alb-ingress.yaml`：

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
  namespace: app-stack
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/address-type: internet
    alb.ingress.kubernetes.io/vswitch-ids: "<vswitch-1>,<vswitch-2>"
spec:
  rules:
  - http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: webapp
            port:
              number: 80
```

```bash
# 替换 vSwitch ID 后应用
# sed -i 's/<vswitch-1>,<vswitch-2>/实际ID/' alb-ingress.yaml
kubectl apply -f alb-ingress.yaml
```

### 阶段五：配置 SLS 日志采集

#### 5.1 确认日志组件已安装

```bash
# ACK Serverless 默认安装 log-ds（日志采集 DaemonSet）
kubectl get pods -n kube-system | grep log
```

#### 5.2 为应用配置日志采集

在 SLS 控制台中：

1. 进入 Project：`devops-learner-lab-log`
2. 应已自动创建 Logstore：`k8s-log-{cluster-id}`
3. 容器标准输出日志已自动采集

#### 5.3 验证日志采集

```bash
# 生成一些测试日志
kubectl exec -n app-stack deploy/webapp -- curl -s http://localhost/

# 等待 1-2 分钟后，在 SLS 控制台查询
# 查询语句示例：
# * | where __tag__:__namespace__ = 'app-stack'
```

### 阶段六：端到端验证

#### 6.1 检查所有资源状态

```bash
echo "=== Pods ==="
kubectl get pods -n app-stack

echo "=== Services ==="
kubectl get svc -n app-stack

echo "=== PVC ==="
kubectl get pvc -n app-stack

echo "=== Ingress ==="
kubectl get ingress -n app-stack

echo "=== Helm Releases ==="
helm list -n app-stack
```

#### 6.2 测试外部访问

```bash
# 获取 ALB 地址
ALB_ADDR=$(kubectl get ingress app-ingress -n app-stack \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "应用访问地址: http://$ALB_ADDR"

# 测试
curl -s http://$ALB_ADDR/ | head -5
curl -s http://$ALB_ADDR/health
```

#### 6.3 测试服务间连通性

```bash
# 从 Web Pod 测试连接 MySQL
kubectl exec -n app-stack deploy/webapp -- \
  sh -c 'echo | nc -w3 mysql.app-stack.svc.cluster.local 3306 && echo "MySQL OK" || echo "MySQL FAIL"'

# 从 Web Pod 测试连接 Redis
kubectl exec -n app-stack deploy/webapp -- \
  sh -c 'echo PING | nc -w3 redis-master.app-stack.svc.cluster.local 6379 && echo "Redis OK" || echo "Redis FAIL"'
```

#### 6.4 验证日志

```bash
# 查看 Pod 日志
kubectl logs -n app-stack deploy/webapp --tail=20

# 在 SLS 控制台查看采集到的日志
# SLS 控制台 → devops-learner-lab-log → k8s-log-{cluster-id}
```

---

## 验证方法

完成以下检查清单：

```bash
# 基础设施验证
echo "1. VPC 存在"
terraform output vpc_id

echo "2. 集群可连接"
kubectl cluster-info | head -1

echo "3. 所有 Pod 运行正常"
kubectl get pods -n app-stack -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.phase}{"\n"}{end}'

echo "4. ALB Ingress 已分配地址"
kubectl get ingress -n app-stack -o jsonpath='{.items[0].status.loadBalancer.ingress[0].hostname}'

echo "5. PVC 已绑定"
kubectl get pvc -n app-stack -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.phase}{"\n"}{end}'

echo "6. Helm Release 状态正常"
helm list -n app-stack --output json | jq '.[].status'
```

全部通过后，你的完整 ACK 环境已搭建完成。

---

## 思考题

1. **为什么 Service CIDR 不能与 VPC CIDR 重叠？** 如果重叠了会发生什么网络问题？
2. **ACK Serverless 的 Pod 网络模型与自建集群有什么不同？** Pod IP 从哪里分配？
3. **SLS 日志采集对应用性能有多大影响？** 如何评估和优化日志采集的资源开销？
4. **如果要将这个环境升级为生产环境，至少需要做哪些安全加固？** 列出 5 项关键措施。
5. **Terraform state 在这个场景中如何管理？** 为什么不能只用本地 state？

---

## 清理步骤

**重要**：所有资源按量计费，实验完成后务必彻底清理。

```bash
# 1. 先删除 K8s 资源（释放 ALB 等云资源）
kubectl delete ingress --all -n app-stack
helm uninstall mysql -n app-stack
helm uninstall redis -n app-stack
kubectl delete pvc --all -n app-stack
kubectl delete namespace app-stack

# 2. 等待 ALB 和云盘释放（约 5-10 分钟）
# 在控制台确认 ALB 实例已删除
# 在控制台确认云盘已释放

# 3. 使用 Terraform 销毁所有资源
cd ~/ack-full-setup
terraform destroy \
  -var="acr_username=<用户名>" \
  -var="acr_password=<密码>" \
  -auto-approve

# 4. 最终检查（在控制台确认）
# - VPC 已删除
# - ACK 集群已删除
# - SLS Project 已删除
# - ACR 镜像仓库已删除（如需要）
# - 没有残留的云盘、ALB 实例

# 5. 清理本地文件
rm -rf ~/ack-full-setup ~/test-app
rm -f ~/.kube/ack-lab-config
```

> **费用提醒**：如果忘记清理，ACK Serverless 的 Pod 和 ALB 会持续计费。建议设置阿里云的费用预警。一个遗留的 ALB 实例约 2-5 元/小时，云盘约 0.5-1 元/天。
