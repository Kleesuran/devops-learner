# Cloud Lab: 连接 ACK 集群并部署应用

> 预计时间：2-3 小时

## 实验目标

- 创建 ACK Serverless 集群
- 获取 kubeconfig 并连接集群
- 在 ACK 上部署多服务应用
- 配置 ALB Ingress 暴露服务
- 验证 SLS 日志采集

## 前置条件

- 阿里云账号已完成实名认证
- 已安装 aliyun CLI 和 kubectl
- 已完成 Module 08 的本地 K8s 实验（了解 Deployment/Service/Ingress）
- 已完成 Module 05 的 Docker 实验（有可用的容器镜像）

## 架构概览

```
                    ┌─── 阿里云 ───────────────────────────────────┐
                    │                                               │
                    │  ┌─── VPC (10.0.0.0/8) ──────────────────┐  │
                    │  │                                         │  │
  用户 ──→ ALB ────│──│──→ webapp-svc → webapp Pods            │  │
                    │  │                    │                    │  │
                    │  │                    ↓                    │  │
                    │  │              api-svc → api Pods         │  │
                    │  │                    │                    │  │
                    │  │                    ↓                    │  │
                    │  │              mysql-svc → MySQL Pod      │  │
                    │  │                                         │  │
                    │  │  ┌─── SLS ───┐                         │  │
                    │  │  │ 日志采集   │ ← 所有 Pod 日志          │  │
                    │  │  └───────────┘                         │  │
                    │  └─────────────────────────────────────────┘  │
                    └───────────────────────────────────────────────┘
```

---

## 步骤 1: 创建 ACK Serverless 集群

### 1.1 使用控制台创建

1. 登录 [阿里云容器服务控制台](https://cs.console.aliyun.com/)
2. 点击「创建集群」→ 选择「ACK Serverless」
3. 配置：
   - 集群名称：`devops-learner`
   - 地域：选择离你最近的（如华东1-杭州）
   - VPC：选择已有或新建一个
   - vSwitch：选择 2 个可用区的 vSwitch
   - Service CIDR：`172.21.0.0/20`（不能与 VPC CIDR 冲突）
   - 日志组件：勾选「使用日志服务」
   - API Server 访问：选择「公网访问」
4. 确认创建，等待 5-10 分钟

### 1.2 使用 Terraform 创建（推荐）

```hcl
# main.tf
provider "alicloud" {
  region = "cn-hangzhou"
}

resource "alicloud_vpc" "main" {
  vpc_name   = "ack-lab-vpc"
  cidr_block = "10.0.0.0/8"
}

resource "alicloud_vswitch" "az_a" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.1.0.0/16"
  zone_id      = "cn-hangzhou-h"
  vswitch_name = "ack-lab-vsw-a"
}

resource "alicloud_vswitch" "az_b" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.2.0.0/16"
  zone_id      = "cn-hangzhou-i"
  vswitch_name = "ack-lab-vsw-b"
}

resource "alicloud_cs_serverless_kubernetes" "ack" {
  name                 = "devops-learner"
  vpc_id               = alicloud_vpc.main.id
  vswitch_ids          = [alicloud_vswitch.az_a.id, alicloud_vswitch.az_b.id]
  new_nat_gateway      = true
  service_cidr         = "172.21.0.0/20"
  sls_internet_enabled = true

  tags = {
    Environment = "learning"
    Project     = "devops-learner"
  }
}

output "cluster_id" {
  value = alicloud_cs_serverless_kubernetes.ack.id
}
```

```bash
terraform init
terraform plan
terraform apply -auto-approve
```

---

## 步骤 2: 获取 kubeconfig 并连接

### 2.1 通过控制台获取

1. 进入容器服务控制台 → 集群 → 点击集群名称
2. 点击「连接信息」标签
3. 复制 kubeconfig 内容

### 2.2 通过 CLI 获取

```bash
# 获取集群 ID
CLUSTER_ID=$(terraform output -raw cluster_id)
# 或从控制台获取

# 获取 kubeconfig
aliyun cs DescribeClusterUserKubeconfig --ClusterId $CLUSTER_ID | jq -r '.config' > ~/.kube/config

# 验证连接
kubectl cluster-info
kubectl get nodes

# 查看集群信息
kubectl get ns
kubectl get pods -A
```

预期输出：
```
$ kubectl get nodes
NAME                      STATUS   ROLES    AGE   VERSION
virtual-node-xxxxx        Ready    <none>   5m    v1.28.3-aliyun.1
```

---

## 步骤 3: 部署应用

### 3.1 创建 Namespace

```bash
kubectl create namespace lab-app
kubectl config set-context --current --namespace=lab-app
```

### 3.2 部署 MySQL

```yaml
# mysql.yaml
apiVersion: v1
kind: Secret
metadata:
  name: mysql-secret
  namespace: lab-app
type: Opaque
stringData:
  MYSQL_ROOT_PASSWORD: "lab-password-123"
  MYSQL_DATABASE: "appdb"
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mysql-pvc
  namespace: lab-app
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 5Gi
  storageClassName: alicloud-disk-ssd
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mysql
  namespace: lab-app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mysql
  template:
    metadata:
      labels:
        app: mysql
    spec:
      containers:
        - name: mysql
          image: mysql:8.0
          ports:
            - containerPort: 3306
          env:
            - name: MYSQL_ROOT_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: mysql-secret
                  key: MYSQL_ROOT_PASSWORD
            - name: MYSQL_DATABASE
              valueFrom:
                secretKeyRef:
                  name: mysql-secret
                  key: MYSQL_DATABASE
          volumeMounts:
            - name: mysql-data
              mountPath: /var/lib/mysql
          resources:
            requests:
              cpu: "250m"
              memory: "512Mi"
            limits:
              cpu: "500m"
              memory: "1Gi"
          readinessProbe:
            exec:
              command: ["mysqladmin", "ping", "-h", "localhost"]
            initialDelaySeconds: 15
            periodSeconds: 10
      volumes:
        - name: mysql-data
          persistentVolumeClaim:
            claimName: mysql-pvc
---
apiVersion: v1
kind: Service
metadata:
  name: mysql-svc
  namespace: lab-app
spec:
  type: ClusterIP
  selector:
    app: mysql
  ports:
    - port: 3306
      targetPort: 3306
```

```bash
kubectl apply -f mysql.yaml
kubectl rollout status deploy/mysql -n lab-app --timeout=120s
```

### 3.3 部署 Web 应用

```yaml
# webapp.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: lab-app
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
          image: nginx:1.25-alpine
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "250m"
              memory: "256Mi"
          readinessProbe:
            httpGet:
              path: /
              port: 80
            initialDelaySeconds: 5
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /
              port: 80
            initialDelaySeconds: 15
            periodSeconds: 30
---
apiVersion: v1
kind: Service
metadata:
  name: webapp-svc
  namespace: lab-app
spec:
  type: ClusterIP
  selector:
    app: webapp
  ports:
    - port: 80
      targetPort: 80
```

```bash
kubectl apply -f webapp.yaml
kubectl rollout status deploy/webapp -n lab-app --timeout=60s
```

---

## 步骤 4: 配置 ALB Ingress

```yaml
# ingress.yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: webapp-ingress
  namespace: lab-app
  annotations:
    alb.ingress.kubernetes.io/address-type: internet
    alb.ingress.kubernetes.io/scheme: internet-facing
spec:
  ingressClassName: alb
  rules:
    - http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: webapp-svc
                port:
                  number: 80
```

```bash
kubectl apply -f ingress.yaml

# 等待 ALB 创建（约 2-5 分钟）
kubectl get ingress -n lab-app -w
```

```bash
# 获取 ALB 地址
ALB_ADDRESS=$(kubectl get ingress webapp-ingress -n lab-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "ALB Address: $ALB_ADDRESS"

# 测试访问
curl -s http://$ALB_ADDRESS/ | head -5
```

---

## 步骤 5: 验证 SLS 日志采集

### 5.1 查看日志 Project

```bash
# 在 SLS 控制台查看
# 日志服务 → 找到 k8s-log-{cluster-id} 项目
# 查看 logstore 中的日志

# 或通过 CLI
aliyun sls GetLogs \
  --project k8s-log-$CLUSTER_ID \
  --logstore stdout-ce7xxx \
  --from $(date -d '1 hour ago' +%s) \
  --to $(date +%s) \
  --query "* | select count(*) as cnt"
```

### 5.2 在控制台查询日志

1. 登录 [SLS 控制台](https://sls.console.aliyun.com/)
2. 找到 `k8s-log-{cluster-id}` 项目
3. 进入 stdout 类型的 logstore
4. 执行查询：

```sql
-- 查看所有 Pod 日志
*

-- 按 Pod 名称过滤
_k8s_pod_name_: webapp-*

-- 查看错误日志
level: ERROR

-- 统计每分钟日志量
* | select date_format(__time__, '%H:%i') as time, count(*) as cnt group by time order by time
```

---

## 步骤 6: 验证与排查

### 验证清单

- [ ] `kubectl get nodes` 显示 Ready 节点
- [ ] `kubectl get pods -n lab-app` 所有 Pod 为 Running
- [ ] `kubectl get svc -n lab-app` Service 有 ClusterIP
- [ ] `kubectl get ingress -n lab-app` Ingress 有 ALB 地址
- [ ] `curl http://<ALB_ADDRESS>/` 返回 Nginx 欢迎页
- [ ] SLS 控制台中能看到 Pod 日志

### 常见问题排查

```bash
# Pod 处于 Pending
kubectl describe pod <pod-name> -n lab-app
# 检查事件，可能是资源不足或 PVC 绑定失败

# ALB Ingress 没有地址
kubectl describe ingress webapp-ingress -n lab-app
# 检查 ALB Ingress Controller 日志
kubectl logs -n kube-system -l app=alb-ingress-controller

# Service 无法访问
kubectl get endpoints -n lab-app
# 确认 endpoints 有 Pod IP

# 日志未采集
kubectl get pods -n kube-system | grep logtail
# 确认 logtail-ds 在运行
```

---

## 清理步骤

**重要**：ACK 实验会产生费用，完成后务必清理！

```bash
# 1. 删除应用资源
kubectl delete namespace lab-app

# 2. 删除 ALB（通过 Ingress 注解或控制台手动删除）
# 在 SLB/ALB 控制台检查是否有残留的负载均衡器

# 3. 如果使用 Terraform 创建集群
terraform destroy -auto-approve

# 4. 如果使用控制台创建集群
# 容器服务控制台 → 集群 → 删除
# 同时手动检查并删除：
# - VPC 和 vSwitch
# - NAT 网关
# - EIP（弹性公网 IP）
# - SLS 项目
# - PVC 对应的云盘

# 5. 验证清理完成
aliyun cs DescribeClustersV1 | jq '.clusters[].name'
# 应该为空或不含 devops-learner
```

---

## 思考题

1. ACK Serverless 与传统 ACK 托管版在计费模型上有什么区别？什么场景下选哪种？
2. ALB Ingress Controller 与 Nginx Ingress Controller 有什么差异？各有什么优缺点？
3. SLS 日志采集的原理是什么？logtail-ds 是如何工作的？
4. 如果要部署到有状态应用（如 MySQL 集群），ACK Serverless 有什么限制？如何解决？
