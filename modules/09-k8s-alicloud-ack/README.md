# Module 09: 阿里云 ACK 实战

> 预计学习时间：8 天

## 学习目标

完成本模块后，你将能够：
- 创建和管理 ACK Serverless 集群
- 将应用部署到 ACK 并配置 ALB Ingress
- 集成 ACR（免密拉取镜像）、SLS（日志采集）
- 使用 Helm 部署复杂应用
- 理解 ACK 与 EKS/GKE 的差异
- 深入管理 ACK 集群（升级、节点池、组件管理）
- 使用 ARMS 进行应用监控和链路追踪
- 优化 ACK 使用成本
- 从 Docker Compose 迁移到 ACK
- 掌握 ACK 安全最佳实践

---

## 1. ACK 集群类型

| 类型 | 控制面 | 节点 | 适用场景 |
|------|--------|------|----------|
| 托管版 | 阿里云托管（免费） | 自管 ECS 节点 | 需要完全控制节点 |
| Serverless | 阿里云托管（免费） | 无需管理节点，按 Pod 计费 | 学习和开发环境 |
| 专有版 | 自建控制面 | 自管节点 | 大型企业，需要完全控制 |

**学习推荐**：ACK Serverless — 控制面免费，按 Pod 实际使用计费，没有空闲节点成本。

---

## 2. 创建 ACK Serverless 集群

### 2.1 控制台创建

1. 登录阿里云控制台 → 容器服务 ACK
2. 创建集群 → 选择「ACK Serverless」
3. 配置：
   - VPC：选择已有或新建
   - vSwitch：至少选择 2 个可用区
   - Service CIDR：172.21.0.0/20（不能与 VPC CIDR 冲突）
   - 日志组件：选择 SLS
4. 确认创建（约 5-10 分钟）

### 2.2 使用 Terraform 创建

```hcl
resource "alicloud_cs_serverless_kubernetes" "ack" {
  name                 = "devops-learner"
  vpc_id               = alicloud_vpc.main.id
  vswitch_ids          = [alicloud_vswitch.main.id]
  new_nat_gateway      = true
  service_cidr         = "172.21.0.0/20"
  sls_internet_enabled = true

  tags = {
    Environment = "learning"
    Project     = "devops-learner"
  }
}
```

### 2.3 连接集群

```bash
# 获取 kubeconfig
aliyun cs DescribeClusterUserKubeconfig --ClusterId <cluster-id>

# 或从控制台下载
# 容器服务 → 集群 → 连接信息 → 复制 kubeconfig

# 保存到本地
mkdir -p ~/.kube
cat > ~/.kube/config << 'EOF'
# 粘贴从控制台获取的 kubeconfig
EOF

# 验证连接
kubectl cluster-info
kubectl get nodes
```

---

## 3. 部署应用到 ACK

### 3.1 配置 ACR 免密拉取

```bash
# 在 ACK 中配置 ACR 免密拉取
# 容器服务 → 集群 → 配置管理 → 配置项
# 或者使用 kubectl

# 创建 docker-registry secret
kubectl create secret docker-registry acr-secret \
  --docker-server=registry.cn-hangzhou.aliyuncs.com \
  --docker-username=<your-username> \
  --docker-password=<your-password>
```

```yaml
# 在 Deployment 中使用
spec:
  template:
    spec:
      imagePullSecrets:
        - name: acr-secret
      containers:
        - name: app
          image: registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1
```

### 3.2 部署示例应用

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: default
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
      imagePullSecrets:
        - name: acr-secret
      containers:
        - name: webapp
          image: registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1
          ports:
            - containerPort: 8080
          resources:
            requests:
              cpu: "250m"
              memory: "256Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 15
          readinessProbe:
            httpGet:
              path: /ready
              port: 8080
            initialDelaySeconds: 5
---
apiVersion: v1
kind: Service
metadata:
  name: webapp-svc
spec:
  type: ClusterIP
  selector:
    app: webapp
  ports:
    - port: 80
      targetPort: 8080
```

---

## 4. ALB Ingress Controller

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: webapp-ingress
  annotations:
    # 使用阿里云 ALB Ingress Controller
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/address-type: internet
    alb.ingress.kubernetes.io/vswitch-ids: "vsw-xxx,vsw-yyy"
    alb.ingress.kubernetes.io/scheme: internet-facing
spec:
  rules:
    - host: app.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: webapp-svc
                port:
                  number: 80
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: api-svc
                port:
                  number: 8080
```

---

## 5. SLS 日志集成

ACK 集群可以自动将容器日志采集到阿里云 SLS。

### 5.1 启用日志采集

在创建集群时选择「使用日志服务」，或者手动配置：

```yaml
# 为 Pod 启用日志采集
apiVersion: v1
kind: Pod
metadata:
  name: webapp
  labels:
    aliyun.logs: "true"
  annotations:
    aliyun.logs.app-stdout: stdout
    aliyun.logs.app-stdout.project: k8s-log-{cluster-id}
    aliyun.logs.app-stdout.logstore: app-stdout
spec:
  containers:
    - name: webapp
      image: myapp:v1
```

### 5.2 在 SLS 中查询日志

```sql
-- 查询错误日志
* and level: ERROR | SELECT count(*) as error_count

-- 查询最近 1 小时的请求延迟
* and method: GET | SELECT avg(latency) as avg_latency, max(latency) as max_latency

-- 按状态码统计
* | SELECT status, count(*) as cnt GROUP BY status ORDER BY cnt DESC
```

---

## 6. Helm 部署

### 6.1 Helm 基础

```bash
# 安装 Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# 添加仓库
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

# 搜索 Chart
helm search repo nginx
helm search hub wordpress         # 搜索 Artifact Hub

# 安装
helm install my-release bitnami/nginx
helm install my-wordpress bitnami/wordpress \
  --set wordpressUsername=admin \
  --set wordpressPassword=secret \
  --set mariadb.auth.password=dbpass

# 管理
helm list                           # 列出已安装
helm upgrade my-release bitnami/nginx --set replicaCount=3
helm rollback my-release 1          # 回滚到版本 1
helm uninstall my-release           # 卸载
```

### 6.2 自定义 Values

```yaml
# values.yaml
replicaCount: 3
image:
  repository: registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp
  tag: v1
service:
  type: ClusterIP
  port: 80
ingress:
  enabled: true
  className: alb
  hosts:
    - host: app.example.com
      paths:
        - path: /
          pathType: Prefix
resources:
  requests:
    cpu: 250m
    memory: 256Mi
  limits:
    cpu: 500m
    memory: 512Mi
```

```bash
helm install myapp ./my-chart -f values.yaml
```

---

## 7. ACK vs EKS vs GKE 对比

| 特性 | ACK | EKS | GKE |
|------|-----|-----|-----|
| 控制面费用 | 免费 | $0.10/hr | 免费（Standard）/ 收费（Autopilot） |
| Serverless | ACK Serverless | Fargate | Autopilot |
| 镜像仓库 | ACR | ECR | Artifact Registry |
| 日志集成 | SLS | CloudWatch | Cloud Logging |
| Ingress | ALB Ingress Controller | ALB/NGINX | GCLB |
| K8s 版本 | 较新 | 较新 | 最新 |
| 自动扩缩 | 节点自动伸缩 | Karpenter/Cluster Autoscaler | Cluster Autoscaler |

**核心 K8s API 完全一致**，差异主要在云服务集成和计费模型。

---

## 8. ACK 集群管理深入

### 8.1 集群升级

ACK 集群升级包括 K8s 版本升级和组件升级两部分：

```bash
# 查看当前集群版本
kubectl version --short

# 查看可升级的版本
# 控制台 → 集群 → 集群信息 → 升级

# 升级注意事项：
# 1. 先在测试环境验证新版本兼容性
# 2. 检查废弃 API（使用 kubectl convert 或 pluto 工具）
# 3. 确保 Pod 配置了 PDB（PodDisruptionBudget）
# 4. 选择业务低峰期执行

# 检查废弃 API
# 安装 pluto
curl -LO https://github.com/FairwindsOps/pluto/releases/latest/download/pluto_linux_amd64.tar.gz
tar xzf pluto_linux_amd64.tar.gz
sudo mv pluto /usr/local/bin/

# 扫描集群中的废弃 API
pluto detect-api-deprecations --target-version v1.28
pluto detect-all-in-cluster --target-version v1.28
```

**升级流程**：
1. **预检查**：控制台会自动检查集群是否满足升级条件
2. **Control Plane 升级**：阿里云自动完成，期间 API Server 可能短暂不可用（通常 < 1 分钟）
3. **节点升级**（托管版需要手动触发）：逐个驱逐节点上的 Pod，升级节点组件
4. **组件升级**：升级 CoreDNS、kube-proxy、CNI 插件等系统组件

```yaml
# 配置 PodDisruptionBudget 保证升级期间应用可用
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: webapp-pdb
spec:
  minAvailable: 1              # 至少保持 1 个 Pod 可用
  selector:
    matchLabels:
      app: webapp
```

### 8.2 组件管理

ACK 集群包含多个系统组件，可以在控制台中管理：

```bash
# 查看集群组件状态
kubectl get pods -n kube-system

# 核心组件列表：
# - CoreDNS: 集群 DNS 服务
# - kube-proxy: 网络代理
# - terway-eniip / flannel: CNI 网络插件
# - logtail-ds: SLS 日志采集
# - nginx-ingress-controller: Ingress 控制器
# - ack-node-problem-detector: 节点问题检测

# 查看组件版本（通过 aliyun CLI）
aliyun cs DescribeClusterAddonsVersion --ClusterId <cluster-id>

# 升级指定组件
aliyun cs UpgradeClusterAddons --ClusterId <cluster-id> \
  --body '[{"component_name":"logtail-ds","version":"v1.0.0"}]'
```

### 8.3 集群审计

ACK 集群默认开启审计日志，记录所有 API Server 的访问行为：

```bash
# 查看审计日志配置
# 控制台 → 集群 → 集群信息 → 审计日志

# 审计日志默认采集到 SLS，可以查询：

# 查询谁删除了 Pod
* and verb:delete and objectRef.resource:pods | SELECT
  user.username,
  objectRef.name,
  objectRef.namespace,
  requestReceivedTimestamp

# 查询异常的高频 API 调用
* | SELECT
  user.username,
  verb,
  count(*) as call_count
  GROUP BY user.username, verb
  HAVING count(*) > 100
  ORDER BY call_count DESC

# 查询 RBAC 拒绝的请求
* and responseStatus.code:403 | SELECT
  user.username,
  verb,
  objectRef.resource,
  objectRef.name
```

---

## 9. 节点池管理

### 9.1 创建多种节点池

节点池是 ACK 中一组具有相同配置的节点集合，可以为不同工作负载配置不同的节点池：

```bash
# 通过 aliyun CLI 创建节点池
aliyun cs CreateClusterNodePool \
  --ClusterId <cluster-id> \
  --body '{
    "nodepool_info": {"name": "general-pool"},
    "scaling_group": {
      "instance_types": ["ecs.g6.xlarge"],
      "desired_size": 3,
      "system_disk_category": "cloud_essd",
      "system_disk_size": 120
    },
    "kubernetes_config": {
      "labels": [{"key": "workload-type", "value": "general"}]
    }
  }'

# 创建 GPU 节点池
aliyun cs CreateClusterNodePool \
  --ClusterId <cluster-id> \
  --body '{
    "nodepool_info": {"name": "gpu-pool"},
    "scaling_group": {
      "instance_types": ["ecs.gn6v-c8g1.2xlarge"],
      "desired_size": 0,
      "system_disk_category": "cloud_essd",
      "system_disk_size": 200
    },
    "kubernetes_config": {
      "labels": [{"key": "workload-type", "value": "gpu"}],
      "taints": [{"key": "nvidia.com/gpu", "value": "true", "effect": "NoSchedule"}]
    }
  }'

# 创建高内存节点池（用于数据库类应用）
aliyun cs CreateClusterNodePool \
  --ClusterId <cluster-id> \
  --body '{
    "nodepool_info": {"name": "highmem-pool"},
    "scaling_group": {
      "instance_types": ["ecs.r6.2xlarge"],
      "desired_size": 2,
      "system_disk_category": "cloud_essd",
      "system_disk_size": 200
    },
    "kubernetes_config": {
      "labels": [{"key": "workload-type", "value": "database"}]
    }
  }'
```

### 9.2 弹性伸缩配置

```bash
# 配置节点池自动伸缩
aliyun cs CreateClusterNodePool \
  --ClusterId <cluster-id> \
  --body '{
    "nodepool_info": {"name": "auto-scale-pool"},
    "scaling_group": {
      "instance_types": ["ecs.g6.xlarge", "ecs.g6.2xlarge"],
      "desired_size": 2,
      "multi_az_policy": "COST_OPTIMIZED",
      "system_disk_category": "cloud_essd",
      "system_disk_size": 120
    },
    "auto_scaling": {
      "enable": true,
      "min_instances": 1,
      "max_instances": 10,
      "type": "cpu_utilization",
      "eip_bandwidth": 5
    }
  }'
```

**弹性伸缩策略**：
- **min_instances / max_instances**：节点数量范围
- **multi_az_policy**：多可用区策略
  - `COST_OPTIMIZED`：成本优先，选择最便宜的实例规格
  - `BALANCE`：均衡分布到各可用区
  - `PRIORITY`：按优先级选择实例规格

```yaml
# 在 Pod 中使用节点选择器调度到特定节点池
apiVersion: v1
kind: Pod
metadata:
  name: gpu-workload
spec:
  nodeSelector:
    workload-type: gpu
  tolerations:
    - key: "nvidia.com/gpu"
      operator: "Equal"
      value: "true"
      effect: "NoSchedule"
  containers:
    - name: trainer
      image: tensorflow/tensorflow:latest-gpu
      resources:
        limits:
          nvidia.com/gpu: 1
```

### 9.3 标签和污点管理

```bash
# 为节点池中的节点添加标签
# 在创建节点池时指定，或手动添加
kubectl label nodes <node-name> workload-type=database

# 为节点添加污点（阻止普通 Pod 调度）
kubectl taint nodes <node-name> dedicated=special-user:NoSchedule

# 查看节点标签
kubectl get nodes --show-labels

# 查看节点污点
kubectl describe node <node-name> | grep Taint

# 节点池标签和污点的典型用法：
# - 通用节点池：无特殊标签，运行普通应用
# - GPU 节点池：taint=nvidia.com/gpu:NoSchedule，只有 GPU 工作负载能调度
# - 数据库节点池：label=disk=ssd，数据库 Pod 通过 nodeSelector 选择
# - 抢占式实例节点池：label=spot=true，运行可中断的批处理任务
```

---

## 10. ACR 镜像仓库

### 10.1 ACR 个人版 vs 企业版

| 特性 | 个人版（免费） | 企业版（收费） |
|------|---------------|---------------|
| 命名空间数量 | 3 个 | 无限制 |
| 仓库数量 | 10 个 | 无限制 |
| 镜像安全扫描 | 基础 | 高级（CVE 数据库持续更新） |
| 跨地域同步 | 不支持 | 支持（自动同步到多个地域） |
| P2P 加速 | 不支持 | 支持（大规模集群快速拉取） |
| 网络访问控制 | 基础 | 支持 VPC 访问、IP 白名单 |
| 镜像签名 | 不支持 | 支持（Notary / Cosign） |
| 适用场景 | 个人学习和开发 | 企业生产环境 |

```bash
# 个人版：创建镜像仓库
# 容器镜像服务 → 实例列表 → 个人版实例 → 命名空间 → 镜像仓库

# 推送镜像到 ACR 个人版
docker login --username=<your-username> registry.cn-hangzhou.aliyuncs.com
docker tag myapp:v1 registry.cn-hangzhou.aliyuncs.com/<namespace>/myapp:v1
docker push registry.cn-hangzhou.aliyuncs.com/<namespace>/myapp:v1

# 企业版：创建镜像仓库
# 容器镜像服务 → 企业版实例 → 实例管理 → 镜像仓库
docker push registry.cn-hangzhou.cr.aliyuncs.com/<instance>/<namespace>/myapp:v1
```

### 10.2 跨地域同步（企业版）

```yaml
# 企业版支持配置跨地域自动同步
# 控制台 → 企业版实例 → 镜像仓库 → 同步规则

# 同步规则配置：
# 源地域: cn-hangzhou
# 目标地域: cn-beijing, cn-shanghai
# 触发条件: 镜像推送时自动同步
# 同步方向: 单向 / 双向

# 使用场景：
# - 多地域部署：镜像自动同步到各 Region 的 ACR，减少拉取延迟
# - 灾备：镜像备份到其他 Region
# - 合规：满足数据本地化要求
```

### 10.3 ACK 配置 ACR 免密拉取（推荐方式）

```bash
# ACK 支持配置 ACR 免密拉取（不需要创建 Secret）
# 控制台 → 集群 → 集群信息 → 容器镜像服务 → 选择 ACR 实例

# 免密拉取原理：
# ACK 通过 RAM 角色自动获取 ACR 临时 Token
# 无需在集群中存储 ACR 密码

# 验证免密拉取
kubectl run test --image=registry.cn-hangzhou.cr.aliyuncs.com/<instance>/<namespace>/myapp:v1 \
  --rm -it --restart=Never --image-pull-policy=Always
```

---

## 11. ARMS 应用监控

### 11.1 ARMS 概述

ARMS（Application Real-Time Monitoring Service）是阿里云的应用性能监控（APM）服务，在 ACK 中集成后可以实现：
- **应用拓扑**：自动发现服务间的调用关系
- **链路追踪**：追踪请求在各服务间的完整链路
- **性能指标**：RT、QPS、错误率等核心指标
- **JVM 监控**：GC、堆内存、线程池等 JVM 指标
- **异常诊断**：自动捕获异常并分析根因

### 11.2 安装 ARMS Agent

```bash
# 方式 1: 通过 ACK 控制台安装
# 集群 → 运维管理 → ARMS 应用监控 → 开启

# 方式 2: 为 Deployment 添加 ARMS 注解
```

```yaml
# Java 应用接入 ARMS
apiVersion: apps/v1
kind: Deployment
metadata:
  name: java-app
spec:
  template:
    metadata:
      labels:
        app: java-app
      annotations:
        # 开启 ARMS Java Agent 自动注入
        armsPilotAutoEnable: "on"
        armsPilotCreateAppName: "my-java-app"
        # ARMS 应用名称（在 ARMS 控制台中显示）
        armsLicenseKey: "<your-license-key>"
    spec:
      containers:
        - name: java-app
          image: registry.cn-hangzhou.aliyuncs.com/my-namespace/java-app:v1
          resources:
            requests:
              cpu: "500m"
              memory: "1Gi"
            limits:
              cpu: "1000m"
              memory: "2Gi"
          # ARMS Agent 会自动注入，不需要修改启动命令
          # 如果需要手动配置：
          # env:
          #   - name: JAVA_TOOL_OPTIONS
          #     value: "-javaagent:/home/admin/ArmsAgent/arms-bootstrap-1.30.0.jar -Darms.licenseKey=<key> -Darms.appName=my-java-app"
```

```yaml
# Go 应用接入 ARMS（使用 OpenTelemetry）
apiVersion: apps/v1
kind: Deployment
metadata:
  name: go-app
spec:
  template:
    metadata:
      labels:
        app: go-app
    spec:
      containers:
        - name: go-app
          image: registry.cn-hangzhou.aliyuncs.com/my-namespace/go-app:v1
          env:
            # 配置 OpenTelemetry 导出到 ARMS
            - name: OTEL_EXPORTER_OTLP_ENDPOINT
              value: "http://arms-opentelemetry.arms:4317"
            - name: OTEL_SERVICE_NAME
              value: "my-go-app"
            - name: OTEL_RESOURCE_ATTRIBUTES
              value: "service.version=1.0,deployment.environment=production"
```

### 11.3 链路追踪

```bash
# 在 ARMS 控制台中查看：
# 1. 应用列表 → 选择应用 → 查看概览
# 2. 接口调用 → 查看各接口的 RT、QPS、错误率
# 3. 链路追踪 → 选择一条请求 → 查看完整调用链

# 链路追踪示例：
# 用户请求 → Ingress → webapp → api-server → mysql
#   12ms      2ms      35ms      120ms      8ms
#
# 通过 TraceID 可以追踪请求在每个服务的耗时、异常信息

# 自定义 Span（在代码中添加）
# Java: @Traced 注解
# Go: otel.Tracer("my-tracer").Start(ctx, "operation-name")
```

### 11.4 ARMS 告警配置

```yaml
# 通过 ARMS 配置告警规则
# 控制台 → ARMS → 报警管理 → 创建报警规则

# 示例告警规则：
# - 接口 RT > 500ms 持续 3 分钟 → 发送钉钉告警
# - 错误率 > 5% 持续 1 分钟 → 发送短信告警
# - JVM 堆内存使用率 > 85% → 发送钉钉告警

# 集成钉钉告警
# 1. 创建钉钉群机器人
# 2. 在 ARMS 报警联系人中添加钉钉 Webhook
# 3. 在报警规则中选择通知方式
```

---

## 12. ACK 成本优化

### 12.1 资源画像

```bash
# 安装 metrics-server（如果未安装）
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# 查看集群资源使用情况
kubectl top nodes
kubectl top pods -A

# 使用 ACK 控制台的成本分析功能
# 控制台 → 集群 → 成本管理 → 资源画像
# 可以查看：
# - 各 Namespace 的资源使用量
# - 各 Deployment 的请求量 vs 实际使用量
# - 资源浪费的 Pod（requests 远大于实际使用）
```

### 12.2 闲置资源清理

```bash
# 查找没有使用的 PVC
kubectl get pvc -A | grep -v "Bound"

# 查找长时间运行的调试 Pod
kubectl get pods -A --field-selector=status.phase=Running | grep -E "debug|test|tmp"

# 查找没有关联 Pod 的 Service
kubectl get svc -A -o json | jq -r '
  .items[] | select(.spec.type == "ClusterIP") |
  .metadata.namespace + "/" + .metadata.name'

# 清理已完成的 Job
kubectl get jobs -A --field-selector=status.successful=1
kubectl delete jobs --field-selector=status.successful=1 -A

# 清理无用的镜像（在节点上）
# crictl rmi --prune

# 使用 ACK 成本优化建议
# 控制台 → 成本分析 → 优化建议
# 系统会自动识别：
# - 过度配置的 Pod（requests 远大于实际使用）
# - 闲置的 SLB / EIP
# - 未使用的云盘（PVC 已删除但 PV 还在）
```

### 12.3 竞价实例节点池

竞价实例（Spot Instance）可以大幅降低成本（通常节省 60-90%），适合可中断的工作负载：

```bash
# 创建竞价实例节点池
aliyun cs CreateClusterNodePool \
  --ClusterId <cluster-id> \
  --body '{
    "nodepool_info": {"name": "spot-pool"},
    "scaling_group": {
      "instance_types": ["ecs.g6.xlarge", "ecs.g6.2xlarge", "ecs.g6.3xlarge"],
      "spot_strategy": "SpotWithPriceLimit",
      "spot_price_limit": [
        {"instance_type": "ecs.g6.xlarge", "price_limit": "0.5"},
        {"instance_type": "ecs.g6.2xlarge", "price_limit": "1.0"},
        {"instance_type": "ecs.g6.3xlarge", "price_limit": "1.5"}
      ],
      "desired_size": 0,
      "system_disk_category": "cloud_essd",
      "system_disk_size": 120
    },
    "auto_scaling": {
      "enable": true,
      "min_instances": 0,
      "max_instances": 20
    },
    "kubernetes_config": {
      "labels": [{"key": "node-type", "value": "spot"}],
      "taints": [{"key": "spot-instance", "value": "true", "effect": "PreferNoSchedule"}]
    }
  }'
```

```yaml
# 将可中断的工作负载调度到竞价实例
apiVersion: apps/v1
kind: Deployment
metadata:
  name: batch-processor
spec:
  replicas: 5
  selector:
    matchLabels:
      app: batch-processor
  template:
    metadata:
      labels:
        app: batch-processor
    spec:
      nodeSelector:
        node-type: spot
      tolerations:
        - key: "spot-instance"
          operator: "Equal"
          value: "true"
          effect: "PreferNoSchedule"
      containers:
        - name: processor
          image: myapp:v1
          command: ["python", "process.py"]
          resources:
            requests:
              cpu: "500m"
              memory: "512Mi"
            limits:
              cpu: "1000m"
              memory: "1Gi"
```

**竞价实例注意事项**：
- 竞价实例可能被阿里云回收（提前 5 分钟通知）
- 适合：批处理任务、CI/CD 构建、数据分析、可重试的任务
- 不适合：数据库、有状态服务、长时间运行的关键服务
- 建议：使用多个实例规格，提高竞价成功率

---

## 13. 从 Docker Compose 迁移到 ACK

### 13.1 Compose 文件示例

```yaml
# docker-compose.yml
version: '3.8'
services:
  web:
    image: myapp:v1
    ports:
      - "80:8080"
    environment:
      - DATABASE_HOST=db
      - REDIS_HOST=cache
    depends_on:
      - db
      - cache
    deploy:
      replicas: 3

  api:
    image: myapi:v1
    ports:
      - "8080:8080"
    environment:
      - DATABASE_HOST=db
    volumes:
      - ./config:/etc/api

  db:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: secret
    volumes:
      - db-data:/var/lib/mysql
    ports:
      - "3306:3306"

  cache:
    image: redis:7
    ports:
      - "6379:6379"

volumes:
  db-data:
```

### 13.2 转换为 K8s 资源

```yaml
# 1. ConfigMap（环境变量和配置）
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
data:
  DATABASE_HOST: "mysql-svc"
  REDIS_HOST: "redis-svc"

---
# 2. Secret（敏感信息）
apiVersion: v1
kind: Secret
metadata:
  name: db-secret
type: Opaque
stringData:
  MYSQL_ROOT_PASSWORD: secret    # stringData 会自动 base64 编码

---
# 3. MySQL Deployment + Service
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mysql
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
          env:
            - name: MYSQL_ROOT_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: db-secret
                  key: MYSQL_ROOT_PASSWORD
          ports:
            - containerPort: 3306
          volumeMounts:
            - name: db-data
              mountPath: /var/lib/mysql
          resources:
            requests:
              cpu: "500m"
              memory: "1Gi"
            limits:
              cpu: "1000m"
              memory: "2Gi"
      volumes:
        - name: db-data
          persistentVolumeClaim:
            claimName: mysql-pvc

---
apiVersion: v1
kind: Service
metadata:
  name: mysql-svc
spec:
  selector:
    app: mysql
  ports:
    - port: 3306
      targetPort: 3306

---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mysql-pvc
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 20Gi
  storageClassName: alicloud-disk-ssd

---
# 4. Redis Deployment + Service
apiVersion: apps/v1
kind: Deployment
metadata:
  name: redis
spec:
  replicas: 1
  selector:
    matchLabels:
      app: redis
  template:
    metadata:
      labels:
        app: redis
    spec:
      containers:
        - name: redis
          image: redis:7
          ports:
            - containerPort: 6379
          resources:
            requests:
              cpu: "250m"
              memory: "256Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"

---
apiVersion: v1
kind: Service
metadata:
  name: redis-svc
spec:
  selector:
    app: redis
  ports:
    - port: 6379
      targetPort: 6379

---
# 5. Web Deployment + Service
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  replicas: 3
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
        - name: web
          image: registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1
          envFrom:
            - configMapRef:
                name: app-config
          ports:
            - containerPort: 8080
          resources:
            requests:
              cpu: "250m"
              memory: "256Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"

---
apiVersion: v1
kind: Service
metadata:
  name: web-svc
spec:
  selector:
    app: web
  ports:
    - port: 80
      targetPort: 8080

---
# 6. API Deployment + Service
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
        - name: api
          image: registry.cn-hangzhou.aliyuncs.com/my-namespace/myapi:v1
          envFrom:
            - configMapRef:
                name: app-config
          ports:
            - containerPort: 8080
          volumeMounts:
            - name: config
              mountPath: /etc/api
          resources:
            requests:
              cpu: "250m"
              memory: "256Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"
      volumes:
        - name: config
          configMap:
            name: api-config

---
apiVersion: v1
kind: Service
metadata:
  name: api-svc
spec:
  selector:
    app: api
  ports:
    - port: 8080
      targetPort: 8080

---
# 7. Ingress（替代端口映射）
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
  annotations:
    kubernetes.io/ingress.class: alb
spec:
  rules:
    - host: app.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: web-svc
                port:
                  number: 80
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: api-svc
                port:
                  number: 8080
```

### 13.3 迁移对照表

| Docker Compose | Kubernetes | 说明 |
|---------------|-----------|------|
| `services` | Deployment + Service | 每个服务对应一个 Deployment |
| `ports` | Service (ClusterIP) + Ingress | 内部用 Service，外部用 Ingress |
| `environment` | ConfigMap / Secret | 环境变量拆分到 ConfigMap 和 Secret |
| `volumes` (文件) | ConfigMap / Secret | 配置文件用 ConfigMap 挂载 |
| `volumes` (数据) | PVC + StorageClass | 持久化数据用 PVC |
| `depends_on` | Init Container | 依赖关系用 Init Container 处理 |
| `deploy.replicas` | Deployment replicas | 副本数 |
| `networks` | Namespace + NetworkPolicy | 网络隔离 |
| 无 | HPA | K8s 特有的自动扩缩容 |
| 无 | Resource requests/limits | K8s 特有的资源管理 |

### 13.4 使用 Kompose 自动转换

```bash
# 安装 kompose
curl -L https://github.com/kubernetes/kompose/releases/latest/download/kompose-linux-amd64 -o kompose
chmod +x kompose && sudo mv kompose /usr/local/bin/

# 转换 docker-compose.yml
kompose convert -f docker-compose.yml -o k8s-resources/

# 生成的文件：
# k8s-resources/web-deployment.yaml
# k8s-resources/web-service.yaml
# k8s-resources/api-deployment.yaml
# k8s-resources/api-service.yaml
# k8s-resources/db-deployment.yaml
# k8s-resources/db-service.yaml
# k8s-resources/db-persistentvolumeclaim.yaml
# k8s-resources/cache-deployment.yaml
# k8s-resources/cache-service.yaml

# 注意：kompose 转换的结果需要手动调整：
# 1. 添加 resource requests/limits
# 2. 修改镜像地址为 ACR 地址
# 3. 添加 Ingress 配置
# 4. 添加健康检查探针
# 5. 环境变量拆分为 ConfigMap 和 Secret
```

---

## 14. Helm 实战进阶

### 14.1 编写自定义 Chart

```bash
# 创建 Chart 骨架
helm create myapp-chart
# 生成的目录结构：
# myapp-chart/
# ├── Chart.yaml          # Chart 元信息
# ├── values.yaml         # 默认配置值
# ├── charts/             # 依赖的子 Chart
# ├── templates/          # 模板文件
# │   ├── deployment.yaml
# │   ├── service.yaml
# │   ├── ingress.yaml
# │   ├── hpa.yaml
# │   ├── _helpers.tpl    # 模板辅助函数
# │   └── NOTES.txt       # 安装后的提示信息
# └── templates/tests/    # Chart 测试
#     └── test-connection.yaml
```

```yaml
# Chart.yaml
apiVersion: v2
name: myapp
description: A Helm chart for myapp deployment
type: application
version: 0.1.0          # Chart 版本
appVersion: "1.0.0"     # 应用版本

# 可选：声明依赖
# dependencies:
#   - name: redis
#     version: "17.x.x"
#     repository: https://charts.bitnami.com/bitnami
#     condition: redis.enabled
```

```yaml
# templates/deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "myapp.fullname" . }}
  labels:
    {{- include "myapp.labels" . | nindent 4 }}
spec:
  replicas: {{ .Values.replicaCount }}
  selector:
    matchLabels:
      {{- include "myapp.selectorLabels" . | nindent 6 }}
  template:
    metadata:
      labels:
        {{- include "myapp.selectorLabels" . | nindent 8 }}
    spec:
      containers:
        - name: {{ .Chart.Name }}
          image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
          imagePullPolicy: {{ .Values.image.pullPolicy }}
          ports:
            - containerPort: {{ .Values.service.port }}
              protocol: TCP
          {{- if .Values.probes.liveness }}
          livenessProbe:
            httpGet:
              path: {{ .Values.probes.liveness.path }}
              port: {{ .Values.service.port }}
            initialDelaySeconds: {{ .Values.probes.liveness.initialDelaySeconds }}
            periodSeconds: {{ .Values.probes.liveness.periodSeconds }}
          {{- end }}
          {{- if .Values.probes.readiness }}
          readinessProbe:
            httpGet:
              path: {{ .Values.probes.readiness.path }}
              port: {{ .Values.service.port }}
            initialDelaySeconds: {{ .Values.probes.readiness.initialDelaySeconds }}
            periodSeconds: {{ .Values.probes.readiness.periodSeconds }}
          {{- end }}
          resources:
            {{- toYaml .Values.resources | nindent 12 }}
          env:
            {{- range $key, $value := .Values.env }}
            - name: {{ $key }}
              value: {{ $value | quote }}
            {{- end }}
```

```yaml
# templates/service.yaml
apiVersion: v1
kind: Service
metadata:
  name: {{ include "myapp.fullname" . }}
  labels:
    {{- include "myapp.labels" . | nindent 4 }}
spec:
  type: {{ .Values.service.type }}
  ports:
    - port: {{ .Values.service.port }}
      targetPort: {{ .Values.service.port }}
      protocol: TCP
  selector:
    {{- include "myapp.selectorLabels" . | nindent 4 }}
```

```yaml
# templates/_helpers.tpl
{{/*
生成完整的资源名称（包含 release 名称）
*/}}
{{- define "myapp.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
通用标签
*/}}
{{- define "myapp.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{ include "myapp.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
选择器标签
*/}}
{{- define "myapp.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}
```

```yaml
# values.yaml（默认值）
replicaCount: 2

image:
  repository: registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp
  tag: "v1"
  pullPolicy: IfNotPresent

service:
  type: ClusterIP
  port: 8080

probes:
  liveness:
    path: /health
    initialDelaySeconds: 15
    periodSeconds: 30
  readiness:
    path: /ready
    initialDelaySeconds: 5
    periodSeconds: 10

resources:
  requests:
    cpu: 250m
    memory: 256Mi
  limits:
    cpu: 500m
    memory: 512Mi

env:
  LOG_LEVEL: "info"
  MAX_CONNECTIONS: "100"

ingress:
  enabled: false
  className: alb
  hosts:
    - host: app.example.com
      paths:
        - path: /
          pathType: Prefix

fullnameOverride: ""
nameOverride: ""
```

```bash
# 安装自定义 Chart
helm install myapp ./myapp-chart \
  --set image.tag=v2 \
  --set replicaCount=3 \
  --set ingress.enabled=true

# 使用自定义 values 文件
helm install myapp ./myapp-chart -f production-values.yaml

# 模板渲染测试（不实际安装）
helm template myapp ./myapp-chart --debug

# lint 检查
helm lint ./myapp-chart
```

### 14.2 Chart 测试

```yaml
# templates/tests/test-connection.yaml
apiVersion: v1
kind: Pod
metadata:
  name: "{{ include "myapp.fullname" . }}-test-connection"
  labels:
    {{- include "myapp.labels" . | nindent 4 }}
  annotations:
    "helm.sh/hook": test
    "helm.sh/hook-delete-policy": before-hook-creation,hook-succeeded
spec:
  containers:
    - name: wget
      image: busybox
      command: ['wget']
      args: ['{{ include "myapp.fullname" . }}:{{ .Values.service.port }}/health']
  restartPolicy: Never
```

```bash
# 运行 Chart 测试
helm test myapp

# 输出示例：
# NAME: myapp
# LAST DEPLOYED: Mon Jan 15 10:00:00 2024
# STATUS: deployed
# REVISION: 1
# TEST SUITE: myapp-test-connection
# Last Started:  Mon Jan 15 10:05:00 2024
# Phase: Succeeded
```

### 14.3 Helm 与 CI/CD 集成

```bash
#!/bin/bash
# ci-deploy.sh — 在 CI Pipeline 中使用 Helm 部署

set -euo pipefail

# 变量
CHART_PATH="./charts/myapp"
RELEASE_NAME="myapp"
NAMESPACE="production"
REGISTRY="registry.cn-hangzhou.aliyuncs.com"
IMAGE_TAG="${CI_COMMIT_SHA:0:8}"    # GitLab CI 变量

# 1. 构建并推送镜像
docker build -t $REGISTRY/my-namespace/myapp:$IMAGE_TAG .
docker push $REGISTRY/my-namespace/myapp:$IMAGE_TAG

# 2. Helm 部署/升级
helm upgrade --install $RELEASE_NAME $CHART_PATH \
  --namespace $NAMESPACE \
  --create-namespace \
  --set image.repository=$REGISTRY/my-namespace/myapp \
  --set image.tag=$IMAGE_TAG \
  --set ingress.enabled=true \
  --set ingress.hosts[0].host=app.example.com \
  --wait \
  --timeout 300s

# 3. 运行测试
helm test $RELEASE_NAME --namespace $NAMESPACE

# 4. 验证部署状态
kubectl rollout status deployment/$RELEASE_NAME -n $NAMESPACE --timeout=120s

echo "Deployed $RELEASE_NAME with image tag $IMAGE_TAG"
```

```yaml
# .gitlab-ci.yml 示例
stages:
  - build
  - deploy-staging
  - deploy-production

build-image:
  stage: build
  script:
    - docker build -t $REGISTRY/myapp:$CI_COMMIT_SHA .
    - docker push $REGISTRY/myapp:$CI_COMMIT_SHA

deploy-staging:
  stage: deploy-staging
  script:
    - helm upgrade --install myapp-staging ./charts/myapp
        --namespace staging --create-namespace
        --set image.tag=$CI_COMMIT_SHA
        --set replicaCount=1
        --wait
  environment:
    name: staging
  only:
    - develop

deploy-production:
  stage: deploy-production
  script:
    - helm upgrade --install myapp-prod ./charts/myapp
        --namespace production --create-namespace
        --set image.tag=$CI_COMMIT_SHA
        --set replicaCount=3
        --wait
    - helm test myapp-prod --namespace production
  environment:
    name: production
  when: manual
  only:
    - main
```

---

## 15. ACK 安全最佳实践

### 15.1 Pod 安全

```yaml
# 使用 SecurityContext 限制 Pod 权限
apiVersion: apps/v1
kind: Deployment
metadata:
  name: secure-app
spec:
  template:
    spec:
      securityContext:
        runAsNonRoot: true           # 禁止以 root 运行
        runAsUser: 1000              # 指定运行用户
        fsGroup: 2000                # 文件组
        seccompProfile:
          type: RuntimeDefault       # 使用默认的 seccomp 配置
      containers:
        - name: app
          image: myapp:v1
          securityContext:
            allowPrivilegeEscalation: false  # 禁止提权
            readOnlyRootFilesystem: true     # 只读根文件系统
            capabilities:
              drop:
                - ALL                # 删除所有 Linux capabilities
              # add:
              #   - NET_BIND_SERVICE  # 只添加需要的 capability
          volumeMounts:
            - name: tmp
              mountPath: /tmp        # 可写的临时目录
            - name: app-data
              mountPath: /app/data   # 可写的数据目录
      volumes:
        - name: tmp
          emptyDir: {}
        - name: app-data
          emptyDir: {}
```

### 15.2 网络策略

```yaml
# 默认拒绝所有入站流量
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: production
spec:
  podSelector: {}
  policyTypes:
    - Ingress

---
# 允许 Ingress Controller 的流量
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-ingress-controller
  namespace: production
spec:
  podSelector: {}
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              name: kube-system
      ports:
        - protocol: TCP
          port: 8080

---
# 允许 DNS 出站
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns
  namespace: production
spec:
  podSelector: {}
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              name: kube-system
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
```

**注意**：ACK Serverless 使用 Terway CNI，原生支持 NetworkPolicy。

### 15.3 镜像签名验证

```bash
# 使用 Cosign 对镜像签名

# 1. 生成密钥对
cosign generate-key-pair

# 2. 对镜像签名
cosign sign --key cosign.key \
  registry.cn-hangzhou.aliyuncs.com/my-namespace/myapp:v1

# 3. 在 ACK 中配置镜像签名验证
# 安装 ack-kubernetes-image-policy-webhook
# 控制台 → 集群 → 应用市场 → 搜索 ack-kubernetes-image-policy-webhook
```

```yaml
# 配置镜像验证策略
apiVersion: v1
kind: ConfigMap
metadata:
  name: image-policy
  namespace: kube-system
data:
  policy.yaml: |
    policies:
      - name: require-signed-images
        namespaceSelector:
          matchLabels:
            image-policy: strict
        images:
          - pattern: "registry.cn-hangzhou.aliyuncs.com/my-namespace/*"
            requiredSignatures: 1
            keys:
              - |
                -----BEGIN PUBLIC KEY-----
                MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...
                -----END PUBLIC KEY-----
```

### 15.4 RBAC 安全加固

```bash
# 安全最佳实践：
# 1. 不使用默认 ServiceAccount
# 2. 最小权限原则
# 3. 定期审计 RBAC 配置

# 查看集群中的 ClusterRoleBinding
kubectl get clusterrolebindings

# 检查是否有过多的 cluster-admin 权限
kubectl get clusterrolebindings | grep cluster-admin

# 使用 rakkess 工具查看当前用户的权限
# kubectl rakkess

# 查看特定 Namespace 的 RBAC
kubectl auth can-i --list -n production
kubectl auth can-i delete pods -n production
kubectl auth can-i create clusterrolebindings
```

---

## 16. 常见 ACK 问题排查

### 16.1 Pod 一直处于 Pending

```bash
# 查看 Pod 事件
kubectl describe pod <pod-name>

# 常见原因：
# 1. ACK Serverless 资源不足
#    → 检查 VPC 的 vSwitch 可用 IP 数量
#    → 检查 ECI 配额是否足够（控制台 → ECI → 配额管理）

# 2. PVC 未绑定
#    → 检查 StorageClass 是否正确
#    → 检查云盘配额
kubectl get pvc
kubectl describe pvc <pvc-name>

# 3. 镜像拉取失败
#    → 检查 ACR 免密拉取配置
#    → 检查 imagePullSecrets
kubectl get events --field-selector reason=Failed

# 4. 安全组限制
#    → 检查安全组是否放行了必要的端口
```

### 16.2 Ingress 无法访问

```bash
# 检查 Ingress 资源
kubectl get ingress
kubectl describe ingress <ingress-name>

# 检查 ALB 状态
# 控制台 → 负载均衡 → ALB → 查看监听器和转发规则

# 常见问题：
# 1. ALB 未正确关联 vSwitch
#    → 检查 annotation 中的 vswitch-ids

# 2. 后端 Service 没有 Endpoints
kubectl get endpoints <service-name>
#    → 确认 Pod 标签与 Service selector 匹配

# 3. 安全组未放行 80/443 端口
#    → 在 ALB 关联的安全组中添加入站规则

# 4. DNS 未解析
#    → 检查域名是否正确解析到 ALB 的 CNAME
nslookup app.example.com
```

### 16.3 节点 NotReady

```bash
# 查看节点状态
kubectl get nodes
kubectl describe node <node-name>

# 常见原因：
# 1. kubelet 异常
#    → SSH 登录节点，检查 kubelet 状态
systemctl status kubelet
journalctl -u kubelet --since "1 hour ago"

# 2. 容器运行时异常
crictl info
systemctl status containerd

# 3. 网络插件异常
kubectl get pods -n kube-system -l k8s-app=terway-eniip
kubectl logs -n kube-system ds/terway-eniip

# 4. 磁盘空间不足
df -h
#    → 清理无用镜像和日志
crictl rmi --prune
journalctl --vacuum-size=500M
```

### 16.4 Pod 网络不通

```bash
# 排查流程：

# 1. 检查 Pod 是否正常运行
kubectl get pod <pod-name> -o wide

# 2. 检查 DNS 解析
kubectl exec -it <pod-name> -- nslookup <service-name>

# 3. 检查 Service Endpoints
kubectl get endpoints <service-name>

# 4. 检查 NetworkPolicy
kubectl get networkpolicy -A

# 5. 检查 Terway ENI 分配
# ACK 使用 Terway CNI，每个 Pod 分配独立的 ENI IP
kubectl get pods -o wide | grep <pod-name>
# 确认 Pod IP 是否在预期范围内

# 6. 检查安全组规则
# 确保节点安全组允许 Pod CIDR 的流量
```

### 16.5 日志采集异常

```bash
# 检查 logtail-ds 状态
kubectl get pods -n kube-system -l k8s-app=logtail-ds
kubectl logs -n kube-system ds/logtail-ds

# 检查 Pod 日志采集注解
kubectl get pod <pod-name> -o yaml | grep aliyun.logs

# 常见问题：
# 1. SLS Project 不存在或权限不足
#    → 检查 logtail-ds 的 RAM 角色权限
#    → 确认 SLS Project 在正确的 Region

# 2. Logstore 不存在
#    → 在 SLS 控制台手动创建 Logstore
#    → 或配置自动创建

# 3. 日志格式不匹配
#    → 检查 SLS 中的索引配置
#    → 确认日志格式（JSON / 正则 / 分隔符）

# 4. 日志量过大导致限流
#    → 在 SLS 中查看是否有限流告警
#    → 调整 logtail-ds 的资源限制
```

---

## 17. 动手实验

### Lab 1: 部署应用到 ACK Serverless

将 Module 08 的应用部署到 ACK Serverless，配置 ALB Ingress 和 SLS 日志。

详见 [labs/01-ack-deploy.md](labs/01-ack-deploy.md)

### Lab 2: 使用 Helm 部署中间件

使用 Helm 在 ACK 上部署 MySQL + Redis，配置持久化存储。

详见 [labs/02-helm-middleware.md](labs/02-helm-middleware.md)

### Lab 3: 编写自定义 Helm Chart

为应用编写自定义 Helm Chart，支持多环境配置。

详见 [labs/03-custom-helm-chart.md](labs/03-custom-helm-chart.md)

### Lab 4: Docker Compose 迁移到 ACK

将一个 Docker Compose 项目迁移到 ACK，包含完整的 K8s 资源配置。

详见 [labs/04-compose-to-ack.md](labs/04-compose-to-ack.md)

### Cloud Lab: 完整 ACK 环境搭建

从零搭建 ACK Serverless 集群，集成 ACR + SLS + ALB。

详见 [cloud-lab/full-ack-setup.md](cloud-lab/full-ack-setup.md)

---

## 下一步

- 自测清单 → [checkpoint.md](checkpoint.md)
- 下一模块 → [Module 10: Terraform IaC](../10-terraform/)
