# Lab 04: NetworkPolicy 网络隔离

> 预计时间：60-90 分钟

## 实验目标

在本实验中，你将：
- 理解 Kubernetes 网络模型和默认行为（Pod 间全部互通）
- 使用 NetworkPolicy 实现前端/后端/数据库三层网络隔离
- 测试允许和拒绝的流量路径
- 掌握 label selector、namespace selector、ipBlock 等规则
- 使用 `kubectl exec` 验证网络连通性

---

## 前置条件

1. 运行中的 Kubernetes 集群
2. 集群必须支持 NetworkPolicy 的网络插件：
   - **kind**：默认使用 kindnet，支持 NetworkPolicy
   - **minikube**：需要启用 Calico 或 Cilium：`minikube start --cni=calico`
   - **阿里云 ACK**：默认支持（Terway 网络插件）
3. `kubectl` 已配置并能连接集群
4. 完成 [Lab 01](01-multi-service.md)，了解多服务部署

> **重要**：如果网络插件不支持 NetworkPolicy，所有规则将被忽略，流量不会被阻断。

---

## 步骤 1: 验证默认网络行为

Kubernetes 默认允许所有 Pod 之间互相通信。

```bash
# 创建测试 namespace
kubectl create namespace netpol-lab
kubectl config set-context --current --namespace=netpol-lab
```

部署三个测试应用模拟三层架构：

```bash
cat > test-apps.yaml << 'EOF'
# ============ 前端 ============
apiVersion: apps/v1
kind: Deployment
metadata:
  name: frontend
spec:
  replicas: 1
  selector:
    matchLabels:
      tier: frontend
  template:
    metadata:
      labels:
        tier: frontend
    spec:
      containers:
        - name: nginx
          image: nginx:alpine
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: 25m
              memory: 32Mi
---
apiVersion: v1
kind: Service
metadata:
  name: frontend-svc
spec:
  selector:
    tier: frontend
  ports:
    - port: 80
      targetPort: 80
---
# ============ 后端 API ============
apiVersion: apps/v1
kind: Deployment
metadata:
  name: backend
spec:
  replicas: 1
  selector:
    matchLabels:
      tier: backend
  template:
    metadata:
      labels:
        tier: backend
    spec:
      containers:
        - name: nginx
          image: nginx:alpine
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: 25m
              memory: 32Mi
---
apiVersion: v1
kind: Service
metadata:
  name: backend-svc
spec:
  selector:
    tier: backend
  ports:
    - port: 80
      targetPort: 80
---
# ============ 数据库 ============
apiVersion: apps/v1
kind: Deployment
metadata:
  name: database
spec:
  replicas: 1
  selector:
    matchLabels:
      tier: database
  template:
    metadata:
      labels:
        tier: database
    spec:
      containers:
        - name: nginx
          image: nginx:alpine
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: 25m
              memory: 32Mi
---
apiVersion: v1
kind: Service
metadata:
  name: database-svc
spec:
  selector:
    tier: database
  ports:
    - port: 80
      targetPort: 80
EOF

kubectl apply -f test-apps.yaml

# 等待所有 Pod 就绪
kubectl wait --for=condition=ready pod \
  -l tier --timeout=60s
```

验证默认行为（全部互通）：

```bash
# 从 frontend 访问 backend
FRONTEND_POD=$(kubectl get pod -l tier=frontend -o jsonpath='{.items[0].metadata.name}')
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://backend-svc
# 预期：返回 nginx 欢迎页面（可以连通）

# 从 frontend 访问 database
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://database-svc
# 预期：返回 nginx 欢迎页面（可以连通）

# 从 backend 访问 database
BACKEND_POD=$(kubectl get pod -l tier=backend -o jsonpath='{.items[0].metadata.name}')
kubectl exec $BACKEND_POD -- wget -qO- --timeout=5 http://database-svc
# 预期：返回 nginx 欢迎页面（可以连通）
```

> 结论：默认情况下，所有 Pod 之间可以自由通信。

---

## 步骤 2: 创建 NetworkPolicy — 隔离数据库层

**目标**：只允许 backend 访问 database，拒绝其他所有来源。

```bash
cat > netpol-database.yaml << 'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: database-allow-backend
spec:
  podSelector:
    matchLabels:
      tier: database                # 策略应用于 database Pod
  policyTypes:
    - Ingress                       # 控制入站流量
  ingress:
    - from:
        - podSelector:
            matchLabels:
              tier: backend         # 只允许 tier=backend 的 Pod 访问
      ports:
        - port: 80
          protocol: TCP
EOF

kubectl apply -f netpol-database.yaml
```

验证隔离效果：

```bash
# 从 backend 访问 database（应该成功）
BACKEND_POD=$(kubectl get pod -l tier=backend -o jsonpath='{.items[0].metadata.name}')
kubectl exec $BACKEND_POD -- wget -qO- --timeout=5 http://database-svc
# 预期：返回 nginx 页面 ✓

# 从 frontend 访问 database（应该失败）
FRONTEND_POD=$(kubectl get pod -l tier=frontend -o jsonpath='{.items[0].metadata.name}')
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://database-svc
# 预期：超时或连接被拒绝 ✗

# 从 frontend 访问 backend（应该成功，还没限制）
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://backend-svc
# 预期：返回 nginx 页面 ✓
```

---

## 步骤 3: 创建 NetworkPolicy — 隔离后端层

**目标**：只允许 frontend 访问 backend。

```bash
cat > netpol-backend.yaml << 'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-allow-frontend
spec:
  podSelector:
    matchLabels:
      tier: backend
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              tier: frontend
      ports:
        - port: 80
          protocol: TCP
EOF

kubectl apply -f netpol-backend.yaml
```

验证：

```bash
# frontend → backend（应该成功）
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://backend-svc
# 预期：成功 ✓

# database → backend（应该失败）
DB_POD=$(kubectl get pod -l tier=database -o jsonpath='{.items[0].metadata.name}')
kubectl exec $DB_POD -- wget -qO- --timeout=5 http://backend-svc
# 预期：超时 ✗

# backend → database（应该成功）
kubectl exec $BACKEND_POD -- wget -qO- --timeout=5 http://database-svc
# 预期：成功 ✓
```

---

## 步骤 4: 创建 NetworkPolicy — 限制前端入站

**目标**：只允许特定 namespace 或 IP 访问 frontend。

```bash
cat > netpol-frontend.yaml << 'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: frontend-allow-ingress
spec:
  podSelector:
    matchLabels:
      tier: frontend
  policyTypes:
    - Ingress
    - Egress                      # 同时控制出站流量
  ingress:
    - from: []                    # 允许所有来源（外部流量）
      ports:
        - port: 80
          protocol: TCP
  egress:
    - to:
        - podSelector:
            matchLabels:
              tier: backend       # 允许访问 backend
      ports:
        - port: 80
          protocol: TCP
    - to:                         # 允许 DNS 查询（否则无法解析 Service 名称）
        - namespaceSelector: {}
      ports:
        - port: 53
          protocol: UDP
        - port: 53
          protocol: TCP
EOF

kubectl apply -f netpol-frontend.yaml
```

> **注意**：`egress` 规则中必须允许 DNS 查询（端口 53），否则 Pod 无法通过 Service 名称访问其他服务。

验证：

```bash
# frontend → backend（应该成功，egress 允许）
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://backend-svc
# 预期：成功 ✓

# frontend → database（应该失败，egress 不允许）
kubectl exec $FRONTEND_POD -- wget -qO- --timeout=5 http://database-svc
# 预期：超时 ✗
```

---

## 步骤 5: 查看和调试 NetworkPolicy

```bash
# 列出所有 NetworkPolicy
kubectl get networkpolicy

# 查看详细信息
kubectl describe networkpolicy database-allow-backend

# 查看完整的 YAML
kubectl get networkpolicy database-allow-backend -o yaml
```

### 网络策略矩阵

```
              → frontend    → backend    → database
frontend →      N/A          ✓ 允许       ✗ 拒绝（egress）
backend  →      ✗ 拒绝       N/A          ✓ 允许
database →      ✗ 拒绝       ✗ 拒绝       N/A
外部     →      ✓ 允许       ✗ 拒绝       ✗ 拒绝
```

---

## 步骤 6: 高级策略 — 使用 ipBlock 和 namespaceSelector

### 6.1 限制外部 IP 访问

```bash
cat > netpol-frontend-restricted.yaml << 'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: frontend-allow-specific-ips
spec:
  podSelector:
    matchLabels:
      tier: frontend
  policyTypes:
    - Ingress
  ingress:
    - from:
        # 允许特定 IP 段
        - ipBlock:
            cidr: 10.244.0.0/16         # 集群内部 Pod 网段
              # 排除特定 IP
              # except:
              #   - 10.244.0.100
        # 允许特定 namespace
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: default
          podSelector:
            matchLabels:
              role: monitoring
      ports:
        - port: 80
EOF

# 仅查看，不应用（会覆盖之前的 frontend 策略）
# kubectl apply -f netpol-frontend-restricted.yaml
```

### 6.2 允许所有出站（DNS + 外部 API）

```bash
cat > netpol-egress-external.yaml << 'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-allow-external
spec:
  podSelector:
    matchLabels:
      tier: backend
  policyTypes:
    - Egress
  egress:
    # 允许访问数据库
    - to:
        - podSelector:
            matchLabels:
              tier: database
      ports:
        - port: 80
    # 允许 DNS
    - to:
        - namespaceSelector: {}
      ports:
        - port: 53
          protocol: UDP
    # 允许访问外部 HTTPS（如调用第三方 API）
    - to:
        - ipBlock:
            cidr: 0.0.0.0/0
              # 排除内网地址
              # except:
              #   - 10.0.0.0/8
              #   - 172.16.0.0/12
              #   - 192.168.0.0/16
      ports:
        - port: 443
          protocol: TCP
EOF
```

---

## 步骤 7: 验证完整流量矩阵

运行一个综合测试脚本：

```bash
cat > test-connectivity.sh << 'SCRIPT'
#!/bin/bash
set -e

FRONTEND=$(kubectl get pod -l tier=frontend -o jsonpath='{.items[0].metadata.name}')
BACKEND=$(kubectl get pod -l tier=backend -o jsonpath='{.items[0].metadata.name}')
DATABASE=$(kubectl get pod -l tier=database -o jsonpath='{.items[0].metadata.name}')

echo "========================================"
echo "   NetworkPolicy 连通性测试"
echo "========================================"

test_connection() {
  local from_pod=$1
  local to_svc=$2
  local expected=$3
  local desc=$4

  if kubectl exec "$from_pod" -- wget -qO- --timeout=3 "http://${to_svc}" >/dev/null 2>&1; then
    result="ALLOWED"
  else
    result="DENIED"
  fi

  if [ "$result" = "$expected" ]; then
    status="PASS"
  else
    status="FAIL"
  fi

  printf "[%s] %-12s → %-12s | Expected: %-7s | Got: %-7s | %s\n" \
    "$status" "$from_pod" "$to_svc" "$expected" "$result" "$desc"
}

echo ""
echo "--- 正常流量（应该允许）---"
test_connection "$FRONTEND" "backend-svc"  "ALLOWED" "frontend → backend"
test_connection "$BACKEND"  "database-svc" "ALLOWED" "backend → database"

echo ""
echo "--- 非法流量（应该拒绝）---"
test_connection "$FRONTEND" "database-svc" "DENIED" "frontend → database (应隔离)"
test_connection "$BACKEND"  "frontend-svc" "DENIED" "backend → frontend (应隔离)"
test_connection "$DATABASE" "backend-svc"  "DENIED" "database → backend (应隔离)"
test_connection "$DATABASE" "frontend-svc" "DENIED" "database → frontend (应隔离)"

echo ""
echo "========================================"
SCRIPT

chmod +x test-connectivity.sh
bash test-connectivity.sh
```

---

## 验证方法

| 检查项 | 命令 | 预期结果 |
|---|---|---|
| NetworkPolicy 已创建 | `kubectl get networkpolicy` | 3 条策略 |
| frontend → backend | `wget` from frontend Pod | 连接成功 |
| backend → database | `wget` from backend Pod | 连接成功 |
| frontend → database | `wget` from frontend Pod | 连接超时 |
| database → backend | `wget` from database Pod | 连接超时 |
| DNS 解析正常 | `nslookup` from any Pod | 能解析 Service 名称 |

---

## 思考题

1. **默认行为**：如果不创建任何 NetworkPolicy，K8s 中的 Pod 网络是什么样的？创建了 NetworkPolicy 后，对未匹配的 Pod 有什么影响？

2. **DNS 陷阱**：在 frontend 的 egress 规则中，为什么必须允许 DNS 流量（端口 53）？如果不允许，会发生什么？

3. **策略叠加**：如果对同一个 Pod 应用多条 NetworkPolicy，它们之间的关系是 AND 还是 OR？

4. **Namespace 隔离**：如何用 NetworkPolicy 实现多租户隔离，确保不同 namespace 的 Pod 不能互相访问？

5. **性能影响**：大量 NetworkPolicy 对集群网络性能有什么影响？在生产环境中需要注意什么？

---

## 清理步骤

```bash
# 删除 NetworkPolicy
kubectl delete networkpolicy --all

# 删除测试应用
kubectl delete -f test-apps.yaml

# 删除 namespace（清理所有资源）
kubectl delete namespace netpol-lab

# 恢复 context
kubectl config set-context --current --namespace=default

# 清理临时文件
rm -f test-connectivity.sh netpol-*.yaml test-apps.yaml
```
