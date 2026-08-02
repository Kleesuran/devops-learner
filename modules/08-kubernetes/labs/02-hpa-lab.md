# Lab 02: 配置 HPA 自动扩缩

> 预计时间：60-90 分钟

## 实验目标

在本实验中，你将：
- 部署 Metrics Server 以提供资源指标
- 创建一个带资源限制的 Deployment
- 配置 HPA（Horizontal Pod Autoscaler）基于 CPU 使用率自动扩缩
- 使用压测工具生成负载，观察自动扩容
- 理解 HPA 的扩缩行为和冷却机制

---

## 前置条件

1. 运行中的 Kubernetes 集群（kind 或 minikube）
2. `kubectl` 已配置并能连接集群
3. 完成 [Lab 01](01-multi-service.md)，了解 Deployment 和 Service 的基本概念

---

## 步骤 1: 安装 Metrics Server

HPA 依赖 Metrics Server 获取 CPU/内存指标。

### minikube

```bash
minikube addons enable metrics-server

# 等待就绪
kubectl wait --for=condition=ready pod \
  -l k8s-app=metrics-server \
  -n kube-system --timeout=90s
```

### kind

```bash
# kind 需要手动安装 Metrics Server
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# kind 集群需要 patch Metrics Server（跳过 TLS 验证）
kubectl patch deployment metrics-server -n kube-system \
  --type='json' \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'

# 等待就绪
kubectl wait --for=condition=ready pod \
  -l k8s-app=metrics-server \
  -n kube-system --timeout=90s
```

验证 Metrics Server：

```bash
kubectl top nodes
# 应该显示节点的 CPU 和内存使用率
```

> **注意**：kind 集群中 `kubectl top nodes` 可能需要等待 1-2 分钟才开始有数据。

---

## 步骤 2: 创建测试应用

部署一个会消耗 CPU 的测试应用。

```bash
cat > hpa-app.yaml << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cpu-consumer
  labels:
    app: cpu-consumer
spec:
  replicas: 1
  selector:
    matchLabels:
      app: cpu-consumer
  template:
    metadata:
      labels:
        app: cpu-consumer
    spec:
      containers:
        - name: app
          image: python:3.12-slim
          command: ["/bin/sh", "-c"]
          args:
            - |
              pip install flask --quiet
              cat > /app/server.py << 'PYEOF'
              import threading, time, math
              from flask import Flask, request, jsonify

              app = Flask(__name__)

              # 全局负载控制
              load_active = False

              def consume_cpu():
                  """持续计算以消耗 CPU"""
                  while load_active:
                      _ = sum(math.sqrt(i) for i in range(100000))

              @app.route("/health")
              def health():
                  return jsonify({"status": "ok"})

              @app.route("/load", methods=["POST"])
              def toggle_load():
                  global load_active
                  data = request.get_json(force=True)
                  load_active = data.get("active", True)
                  if load_active:
                      for _ in range(4):      # 启动多个线程消耗 CPU
                          t = threading.Thread(target=consume_cpu, daemon=True)
                          t.start()
                  return jsonify({"load_active": load_active})

              @app.route("/status")
              def status():
                  return jsonify({"load_active": load_active})

              if __name__ == "__main__":
                  app.run(host="0.0.0.0", port=8080)
              PYEOF
              mkdir -p /app && python /app/server.py
          ports:
            - containerPort: 8080
          resources:
            requests:
              cpu: 100m              # 请求 0.1 核
              memory: 64Mi
            limits:
              cpu: 200m              # 上限 0.2 核
              memory: 128Mi
          readinessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 20
            periodSeconds: 5
---
apiVersion: v1
kind: Service
metadata:
  name: cpu-consumer-svc
spec:
  type: ClusterIP
  selector:
    app: cpu-consumer
  ports:
    - port: 80
      targetPort: 8080
EOF

kubectl apply -f hpa-app.yaml
```

等待应用就绪：

```bash
kubectl wait --for=condition=ready pod \
  -l app=cpu-consumer --timeout=120s

kubectl get pods -l app=cpu-consumer
```

---

## 步骤 3: 创建 HPA

### 方法一：使用 YAML

```bash
cat > hpa.yaml << 'EOF'
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: cpu-consumer-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: cpu-consumer
  minReplicas: 1
  maxReplicas: 5
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 30     # CPU 使用率超过 30% 时扩容
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 30     # 扩容冷却 30 秒
      policies:
        - type: Pods
          value: 2                        # 每次最多扩 2 个
          periodSeconds: 60
    scaleDown:
      stabilizationWindowSeconds: 120     # 缩容冷却 120 秒（更保守）
      policies:
        - type: Pods
          value: 1
          periodSeconds: 60
EOF

kubectl apply -f hpa.yaml
```

### 方法二：使用命令行（快速创建）

```bash
kubectl autoscale deployment cpu-consumer \
  --cpu-percent=30 \
  --min=1 \
  --max=5
```

查看 HPA 状态：

```bash
kubectl get hpa
kubectl describe hpa cpu-consumer-hpa
```

---

## 步骤 4: 观察初始状态

```bash
# 查看当前副本数
kubectl get deployment cpu-consumer

# 查看 HPA 详情
kubectl get hpa cpu-consumer-hpa -o yaml

# 持续监控（每 2 秒刷新）
watch -n 2 'kubectl get hpa && echo "---" && kubectl get pods -l app=cpu-consumer'
```

当前状态应该是：1 个 Pod，CPU 使用率较低（< 30%）。

---

## 步骤 5: 生成负载触发扩容

### 5.1 安装压测工具

```bash
# 安装 hey（Go 编写的 HTTP 压测工具）
# macOS
brew install hey

# Linux
curl -s https://raw.githubusercontent.com/rakyll/hey/master/install.sh | bash

# 或使用 Apache ab（通常已预装）
# ab -n 1000 -c 10 http://URL/
```

### 5.2 开启 CPU 负载

```bash
# 获取 Service 的 ClusterIP
SVC_IP=$(kubectl get svc cpu-consumer-svc -o jsonpath='{.spec.clusterIP}')

# 开启负载（启动 CPU 密集型计算）
kubectl exec deploy/cpu-consumer -- \
  curl -s -X POST http://localhost:8080/load \
  -H "Content-Type: application/json" \
  -d '{"active": true}'

echo "Load activated!"
```

### 5.3 使用 hey 持续请求

```bash
# 持续发送请求 5 分钟
hey -z 5m -c 50 http://$SVC_IP/health &
```

### 5.4 观察扩容过程

```bash
# 在另一个终端观察
watch -n 3 'echo "=== HPA ===" && kubectl get hpa && echo "=== Pods ===" && kubectl get pods -l app=cpu-consumer'
```

预期观察到的过程：

```
时间线：
T+0s    → 1 Pod, CPU ~5%
T+30s   → CPU 使用率上升，超过 30% 阈值
T+60s   → HPA 触发扩容 → 2-3 Pods
T+90s   → CPU 仍然高 → 继续扩容 → 4-5 Pods
T+120s  → 达到 maxReplicas=5，不再扩容
```

```bash
# 查看 HPA 事件
kubectl describe hpa cpu-consumer-hpa | tail -20
```

---

## 步骤 6: 停止负载观察缩容

```bash
# 关闭 CPU 负载
kubectl exec deploy/cpu-consumer -- \
  curl -s -X POST http://localhost:8080/load \
  -H "Content-Type: application/json" \
  -d '{"active": false}'

# 停止 hey 压测
kill %1 2>/dev/null
```

观察缩容过程：

```bash
watch -n 5 'echo "=== HPA ===" && kubectl get hpa && echo "=== Pods ===" && kubectl get pods -l app=cpu-consumer'
```

预期缩容过程：

```
T+0s    → 5 Pods, CPU 使用率开始下降
T+120s  → 缩容冷却期结束，开始缩容 → 4 Pods
T+180s  → 继续缩容 → 3 Pods → 2 Pods
T+300s  → 最终回到 1 Pod（minReplicas）
```

> **注意**：缩容比扩容更慢，这是设计上的保守策略，避免频繁抖动。

---

## 步骤 7: 查看指标和历史

```bash
# 查看 Pod 的实时资源使用
kubectl top pods -l app=cpu-consumer

# 查看节点的资源使用
kubectl top nodes

# 查看 HPA 的详细指标
kubectl get hpa cpu-consumer-hpa -o yaml | grep -A 20 "status:"

# 查看 HPA 相关事件
kubectl get events --field-selector reason=SuccessfulRescale --sort-by='.lastTimestamp'
```

---

## 验证方法

| 检查项 | 命令 | 预期结果 |
|---|---|---|
| Metrics Server 运行 | `kubectl top nodes` | 显示 CPU/内存数据 |
| HPA 已创建 | `kubectl get hpa` | 显示 TARGETS 如 `15%/30%` |
| 扩容触发 | 开启负载后观察 | Pod 数从 1 增加到多个 |
| 缩容触发 | 关闭负载后等待 | Pod 数逐渐减少回 1 |
| 不超过 maxReplicas | 观察最大值 | 最多 5 个 Pod |

---

## 思考题

1. **资源限制**：为什么 HPA 必须设置 `resources.requests.cpu`？如果没有设置 request，HPA 能正常工作吗？

2. **扩容阈值**：将 `averageUtilization` 从 30 改为 80，扩容行为会有什么不同？在什么场景下你会选择更低的阈值？

3. **冷却机制**：`scaleUp.stabilizationWindowSeconds` 和 `scaleDown.stabilizationWindowSeconds` 为什么通常设置不同的值？缩容为什么需要更长的冷却期？

4. **多种指标**：HPA 可以同时基于 CPU 和内存进行扩缩吗？如何配置？在什么场景下需要同时监控多个指标？

5. **实际场景**：一个 Web 应用的 QPS 突然翻倍，但 CPU 使用率没有明显变化（因为瓶颈在数据库），HPA 能解决这个问题吗？需要什么类型的 autoscaler？

---

## 清理步骤

```bash
# 删除 HPA
kubectl delete hpa cpu-consumer-hpa

# 删除应用
kubectl delete -f hpa-app.yaml

# 如果不再需要，删除整个集群
# kind delete cluster --name devops-lab
# minikube delete
```
