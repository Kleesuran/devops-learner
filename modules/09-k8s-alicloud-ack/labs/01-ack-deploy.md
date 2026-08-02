# 实验 01：部署应用到 ACK Serverless

> 预计用时：45 分钟

## 实验目标

- 配置 ACR 镜像拉取凭证（imagePullSecret）
- 在 ACK Serverless 集群中创建 Deployment、Service、ALB Ingress
- 验证应用可通过公网 ALB 地址访问
- 掌握 ACK Serverless 下 Pod 调度的基本行为

---

## 前置条件

1. 已创建 ACK Serverless 集群并能通过 `kubectl` 连接（参考 README 2.3 节）
2. 已在 ACR（容器镜像服务）中推送了一个 Web 应用镜像，例如：
   - 镜像地址：`registry.cn-hangzhou.aliyuncs.com/devops-learner/webapp:v1`
   - 如果还没有镜像，可使用以下 Dockerfile 快速构建：

```dockerfile
FROM nginx:1.25-alpine
RUN echo '<h1>Hello from ACK Serverless!</h1>' > /usr/share/nginx/html/index.html
EXPOSE 80
```

```bash
# 构建并推送
docker build -t registry.cn-hangzhou.aliyuncs.com/devops-learner/webapp:v1 .
docker login --username=<阿里云账号> registry.cn-hangzhou.aliyuncs.com
docker push registry.cn-hangzhou.aliyuncs.com/devops-learner/webapp:v1
```

3. `kubectl` 可以正常执行命令：`kubectl get nodes` 无报错

---

## 详细步骤

### 步骤 1：创建 Namespace

为本次实验创建独立的 Namespace，避免与其他项目冲突：

```bash
kubectl create namespace lab01
```

### 步骤 2：配置 ACR 镜像拉取凭证

ACK Serverless 拉取 ACR 私有镜像需要 imagePullSecret。

**方式一：手动创建 Secret**

```bash
kubectl create secret docker-registry acr-secret \
  --namespace lab01 \
  --docker-server=registry.cn-hangzhou.aliyuncs.com \
  --docker-username=<你的阿里云账号> \
  --docker-password=<你的密码>
```

**方式二：配置 ACK 免密拉取（推荐）**

1. 进入容器服务控制台 → 集群 → 选择你的集群
2. 左侧菜单 → 「实例」→ 「免密拉取」
3. 开启「免密拉取 ACR 镜像」功能，选择对应的 ACR 实例

> 开启免密拉取后，ACK 会自动为每个 Namespace 创建名为 `aliyun-acr-credential-helper` 的 Secret，无需手动管理凭证。

验证 Secret 是否就绪：

```bash
kubectl get secrets -n lab01
# 应看到 acr-secret 或 aliyun-acr-credential-helper
```

### 步骤 3：创建 Deployment

创建文件 `deployment.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: lab01
  labels:
    app: webapp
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
      # 如果未开启免密拉取，取消下面的注释
      # imagePullSecrets:
      # - name: acr-secret
      containers:
      - name: webapp
        image: registry.cn-hangzhou.aliyuncs.com/devops-learner/webapp:v1
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: "250m"
            memory: "256Mi"
          limits:
            cpu: "500m"
            memory: "512Mi"
        # 存活探针
        livenessProbe:
          httpGet:
            path: /
            port: 80
          initialDelaySeconds: 5
          periodSeconds: 10
        # 就绪探针
        readinessProbe:
          httpGet:
            path: /
            port: 80
          initialDelaySeconds: 3
          periodSeconds: 5
```

应用配置：

```bash
kubectl apply -f deployment.yaml
```

### 步骤 4：创建 Service

创建文件 `service.yaml`：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: webapp-svc
  namespace: lab01
spec:
  selector:
    app: webapp
  ports:
  - port: 80
    targetPort: 80
    protocol: TCP
  type: ClusterIP
```

应用配置：

```bash
kubectl apply -f service.yaml
```

> 在 ACK Serverless 中，Service 使用 ClusterIP 即可，外部访问通过 Ingress 暴露。

### 步骤 5：创建 ALB Ingress

ACK Serverless 使用 ALB Ingress Controller（而非 Nginx Ingress）。创建文件 `ingress.yaml`：

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: webapp-ingress
  namespace: lab01
  annotations:
    # 指定使用 ALB Ingress
    kubernetes.io/ingress.class: alb
    # ALB 实例类型：internet 表示公网
    alb.ingress.kubernetes.io/address-type: internet
    # 指定 ALB 的 vSwitch（至少需要 2 个可用区）
    alb.ingress.kubernetes.io/vswitch-ids: "<vswitch-id-1>,<vswitch-id-2>"
spec:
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

> **注意**：请将 `<vswitch-id-1>` 和 `<vswitch-id-2>` 替换为你集群所在 VPC 中不同可用区的 vSwitch ID。可在 VPC 控制台查看。

应用配置：

```bash
kubectl apply -f ingress.yaml
```

### 步骤 6：等待 ALB 就绪

ALB Ingress 创建后，ACK 会自动创建 ALB 实例，通常需要 2-5 分钟：

```bash
# 观察 Ingress 状态
kubectl get ingress -n lab01 -w

# 当 ADDRESS 列出现 ALB 的 DNS 名称时，表示就绪
# NAME               CLASS   HOSTS   ADDRESS                              PORTS
# webapp-ingress     alb     *       alb-xxxx.cn-hangzhou.alb.aliyuncs.com  80
```

---

## 验证方法

### 1. 检查 Pod 状态

```bash
kubectl get pods -n lab01 -o wide
# 所有 Pod 应为 Running 状态，READY 为 1/1
```

### 2. 检查 Service 端点

```bash
kubectl get endpoints webapp-svc -n lab01
# ENDPOINTS 列应显示 2 个 Pod IP
```

### 3. 测试外部访问

```bash
# 获取 ALB 地址
ALB_ADDR=$(kubectl get ingress webapp-ingress -n lab01 -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "ALB 地址: $ALB_ADDR"

# 使用 curl 测试
curl http://$ALB_ADDR/
# 期望输出: <h1>Hello from ACK Serverless!</h1>
```

### 4. 检查 Pod 日志

```bash
kubectl logs -n lab01 -l app=webapp --tail=20
```

### 5. 测试滚动更新

```bash
# 更新镜像版本
kubectl set image deployment/webapp webapp=registry.cn-hangzhou.aliyuncs.com/devops-learner/webapp:v2 -n lab01

# 观察滚动更新过程
kubectl rollout status deployment/webapp -n lab01
```

---

## 思考题

1. **ACK Serverless 与传统 K8s 集群在 Pod 调度上有什么区别？** 提示：想想 Pod 运行在哪里。
2. **ALB Ingress 与 Nginx Ingress 在架构上有什么本质不同？** 提示：考虑控制面和数据面。
3. **如果 Pod 的 readinessProbe 持续失败，ALB 会如何处理流量分配？** 实际测试一下。
4. **为什么 ACK Serverless 中 Service 使用 ClusterIP 就够了？** 如果改成 LoadBalancer 类型会怎样？

---

## 清理步骤

实验完成后，清理所有资源以避免持续计费：

```bash
# 删除 Ingress（ALB 实例会产生费用）
kubectl delete ingress webapp-ingress -n lab01

# 等待 ALB 实例释放（在控制台确认 ALB 已删除）
kubectl get ingress -n lab01

# 删除其余资源
kubectl delete namespace lab01

# 验证清理完成
kubectl get all -n lab01
# 应返回 No resources found
```

> **重要**：ACK Serverless 按 Pod 实际使用资源计费。即使 Pod 处于 Running 状态也会持续产生费用，实验完成后请及时清理。ALB 实例也会产生费用，务必确认已释放。
