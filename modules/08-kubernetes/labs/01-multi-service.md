# Lab 01: 部署多服务应用

> 预计时间：90-120 分钟

## 实验目标

在本实验中，你将：
- 在本地 kind 或 minikube 集群上部署一个三服务应用（Web 前端 + API 后端 + PostgreSQL 数据库）
- 编写 Deployment、Service、ConfigMap、Secret 资源清单
- 配置 Ingress 实现外部访问
- 验证服务间的网络通信
- 使用 kubectl 进行日常运维操作

---

## 前置条件

1. 本地安装 [kind](https://kind.sigs.k8s.io/) 或 [minikube](https://minikube.sigs.k8s.io/)
2. 安装 `kubectl`（版本与集群匹配）
3. 安装 [Ingress Controller](https://kind.sigs.k8s.io/docs/user/ingress/)（kind 需要额外配置）
4. 基本的 Docker 和 Kubernetes 概念（参考 Module 08 README）

---

## 步骤 1: 创建本地集群

### 使用 kind（推荐）

```bash
# 创建 kind 配置文件
cat > kind-config.yaml << 'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: InitConfiguration
        nodeRegistration:
          kubeletExtraArgs:
            node-labels: "ingress-ready=true"
    extraPortMappings:
      - containerPort: 80
        hostPort: 80
        protocol: TCP
      - containerPort: 443
        hostPort: 443
        protocol: TCP
  - role: worker
EOF

# 创建集群
kind create cluster --name devops-lab --config kind-config.yaml

# 验证集群
kubectl cluster-info --context kind-devops-lab
kubectl get nodes
```

### 安装 Ingress Controller（kind）

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

# 等待 Ingress Controller 就绪
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=90s
```

---

## 步骤 2: 创建 Namespace

```bash
kubectl create namespace multi-service
kubectl config set-context --current --namespace=multi-service
```

---

## 步骤 3: 部署 PostgreSQL 数据库

### 3.1 创建 Secret（存储密码）

```bash
# 方法一：命令行创建
kubectl create secret generic postgres-secret \
  --from-literal=POSTGRES_PASSWORD=devops-lab-2024 \
  --from-literal=POSTGRES_USER=appuser \
  --from-literal=POSTGRES_DB=appdb

# 方法二：YAML 文件（密码需要 base64 编码）
cat > postgres-secret.yaml << 'EOF'
apiVersion: v1
kind: Secret
metadata:
  name: postgres-secret
type: Opaque
stringData:                        # stringData 会自动 base64 编码
  POSTGRES_PASSWORD: devops-lab-2024
  POSTGRES_USER: appuser
  POSTGRES_DB: appdb
EOF
```

### 3.2 创建 ConfigMap（存储配置）

```bash
cat > postgres-config.yaml << 'EOF'
apiVersion: v1
kind: ConfigMap
metadata:
  name: postgres-config
data:
  POSTGRES_PORT: "5432"
  POSTGRES_HOST: postgres-svc        # 使用 Service 名称作为主机名
  POSTGRES_SSLMODE: disable
  init.sql: |
    CREATE TABLE IF NOT EXISTS items (
      id SERIAL PRIMARY KEY,
      name VARCHAR(100) NOT NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    );
    INSERT INTO items (name) VALUES ('sample-item-1'), ('sample-item-2');
EOF
```

### 3.3 创建 Deployment 和 Service

```bash
cat > postgres.yaml << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: postgres
  labels:
    app: postgres
spec:
  replicas: 1
  selector:
    matchLabels:
      app: postgres
  template:
    metadata:
      labels:
        app: postgres
    spec:
      containers:
        - name: postgres
          image: postgres:16-alpine
          ports:
            - containerPort: 5432
          envFrom:
            - secretRef:
                name: postgres-secret
            - configMapRef:
                name: postgres-config
          volumeMounts:
            - name: init-script
              mountPath: /docker-entrypoint-initdb.d
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              cpu: 500m
              memory: 256Mi
          readinessProbe:
            exec:
              command:
                - pg_isready
                - -U
                - $(POSTGRES_USER)
            initialDelaySeconds: 5
            periodSeconds: 10
          livenessProbe:
            exec:
              command:
                - pg_isready
                - -U
                - $(POSTGRES_USER)
            initialDelaySeconds: 15
            periodSeconds: 20
      volumes:
        - name: init-script
          configMap:
            name: postgres-config
            items:
              - key: init.sql
                path: init.sql
---
apiVersion: v1
kind: Service
metadata:
  name: postgres-svc
spec:
  type: ClusterIP                      # 仅集群内部可访问
  selector:
    app: postgres
  ports:
    - port: 5432
      targetPort: 5432
EOF
```

应用资源：

```bash
kubectl apply -f postgres-secret.yaml
kubectl apply -f postgres-config.yaml
kubectl apply -f postgres.yaml
```

---

## 步骤 4: 部署 API 后端

创建一个简单的 Python API 服务。

```bash
cat > api-deployment.yaml << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  labels:
    app: api
    tier: backend
spec:
  replicas: 2
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
        tier: backend
    spec:
      containers:
        - name: api
          # 使用一个自带 HTTP 服务的测试镜像
          image: python:3.12-slim
          command: ["/bin/sh", "-c"]
          args:
            - |
              pip install flask psycopg2-binary --quiet
              cat > /app/server.py << 'PYEOF'
              import os, json
              from flask import Flask, jsonify
              import psycopg2

              app = Flask(__name__)

              def get_db():
                  return psycopg2.connect(
                      host=os.environ.get("POSTGRES_HOST", "postgres-svc"),
                      port=os.environ.get("POSTGRES_PORT", "5432"),
                      user=os.environ.get("POSTGRES_USER", "appuser"),
                      password=os.environ.get("POSTGRES_PASSWORD"),
                      dbname=os.environ.get("POSTGRES_DB", "appdb")
                  )

              @app.route("/health")
              def health():
                  return jsonify({"status": "ok", "service": "api"})

              @app.route("/api/items")
              def get_items():
                  try:
                      conn = get_db()
                      cur = conn.cursor()
                      cur.execute("SELECT id, name, created_at FROM items ORDER BY id")
                      rows = cur.fetchall()
                      cur.close()
                      conn.close()
                      items = [{"id": r[0], "name": r[1], "created_at": str(r[2])} for r in rows]
                      return jsonify({"items": items, "source": "api-service"})
                  except Exception as e:
                      return jsonify({"error": str(e)}), 500

              if __name__ == "__main__":
                  app.run(host="0.0.0.0", port=5000)
              PYEOF
              mkdir -p /app && python /app/server.py
          ports:
            - containerPort: 5000
          envFrom:
            - secretRef:
                name: postgres-secret
            - configMapRef:
                name: postgres-config
          resources:
            requests:
              cpu: 50m
              memory: 64Mi
            limits:
              cpu: 200m
              memory: 128Mi
          readinessProbe:
            httpGet:
              path: /health
              port: 5000
            initialDelaySeconds: 30     # 等待 pip install 完成
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health
              port: 5000
            initialDelaySeconds: 45
            periodSeconds: 15
---
apiVersion: v1
kind: Service
metadata:
  name: api-svc
spec:
  type: ClusterIP
  selector:
    app: api
  ports:
    - port: 5000
      targetPort: 5000
EOF

kubectl apply -f api-deployment.yaml
```

---

## 步骤 5: 部署 Web 前端

```bash
cat > web-deployment.yaml << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  labels:
    app: web
    tier: frontend
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
        tier: frontend
    spec:
      containers:
        - name: web
          image: nginx:alpine
          ports:
            - containerPort: 80
          volumeMounts:
            - name: nginx-config
              mountPath: /etc/nginx/conf.d
          resources:
            requests:
              cpu: 25m
              memory: 32Mi
            limits:
              cpu: 100m
              memory: 64Mi
          readinessProbe:
            httpGet:
              path: /
              port: 80
            initialDelaySeconds: 5
            periodSeconds: 10
      volumes:
        - name: nginx-config
          configMap:
            name: web-nginx-config
---
# Nginx 配置：将请求代理到 API 服务
apiVersion: v1
kind: ConfigMap
metadata:
  name: web-nginx-config
data:
  default.conf: |
    server {
        listen 80;
        server_name localhost;

        location / {
            root /usr/share/nginx/html;
            index index.html;
        }

        location /api/ {
            proxy_pass http://api-svc:5000;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
        }

        location /health {
            return 200 '{"status":"ok","service":"web"}';
            add_header Content-Type application/json;
        }
    }
  index.html: |
    <!DOCTYPE html>
    <html>
    <head><title>DevOps Lab - Multi Service</title></head>
    <body>
      <h1>Multi-Service Application</h1>
      <p>Web Frontend is running!</p>
      <p><a href="/api/items">View Items from API + DB</a></p>
      <script>
        fetch('/api/items')
          .then(r => r.json())
          .then(data => {
            const list = document.createElement('ul');
            (data.items || []).forEach(item => {
              const li = document.createElement('li');
              li.textContent = item.name + ' (id: ' + item.id + ')';
              list.appendChild(li);
            });
            document.body.appendChild(list);
          });
      </script>
    </body>
    </html>
---
apiVersion: v1
kind: Service
metadata:
  name: web-svc
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - port: 80
      targetPort: 80
EOF

kubectl apply -f web-deployment.yaml
```

---

## 步骤 6: 配置 Ingress

```bash
cat > ingress.yaml << 'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
spec:
  ingressClassName: nginx
  rules:
    - host: lab.local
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
                  number: 5000
EOF

kubectl apply -f ingress.yaml
```

添加本地 DNS 解析：

```bash
# Linux / macOS
echo "127.0.0.1 lab.local" | sudo tee -a /etc/hosts
```

---

## 步骤 7: 验证部署

```bash
# 查看所有资源
kubectl get all
kubectl get ingress

# 查看 Pod 状态
kubectl get pods -o wide

# 查看 Service 端点
kubectl get endpoints
```

### 验证服务间通信

```bash
# 1. 从 Web Pod 内部访问 API
WEB_POD=$(kubectl get pod -l app=web -o jsonpath='{.items[0].metadata.name}')
kubectl exec $WEB_POD -- wget -qO- http://api-svc:5000/health
# 预期输出：{"service":"api","status":"ok"}

# 2. 从 API Pod 内部访问 PostgreSQL
API_POD=$(kubectl get pod -l app=api -o jsonpath='{.items[0].metadata.name}')
kubectl exec $API_POD -- python -c "
import psycopg2, os
conn = psycopg2.connect(
    host='postgres-svc', port='5432',
    user='appuser', password='devops-lab-2024',
    dbname='appdb'
)
cur = conn.cursor()
cur.execute('SELECT count(*) FROM items')
print(f'Items in DB: {cur.fetchone()[0]}')
conn.close()
"
# 预期输出：Items in DB: 2

# 3. 通过 Ingress 访问应用
curl http://lab.local/
curl http://lab.local/api/items
# 预期输出包含 items 列表
```

---

## 验证方法

| 检查项 | 命令 | 预期结果 |
|---|---|---|
| 所有 Pod Running | `kubectl get pods` | 5 个 Pod 全部 Running |
| Service 有 Endpoints | `kubectl get endpoints` | 每个 Service 都有 IP |
| DB 数据已初始化 | `curl http://lab.local/api/items` | 返回 2 条 item |
| 前端能访问 | `curl http://lab.local/` | 返回 HTML 页面 |
| API 代理正常 | `curl http://lab.local/api/items` | 返回 JSON 数据 |
| 健康检查通过 | `kubectl describe pod -l app=api` | readinessProbe 显示正常 |

---

## 思考题

1. **Service 发现**：API 如何通过 `postgres-svc` 这个名字找到数据库 Pod？如果创建多个数据库 Pod，Service 会怎么处理？

2. **ConfigMap vs Secret**：哪些数据应该放在 Secret 中？ConfigMap 和 Secret 在 K8s 内部的处理有什么区别？

3. **探针区别**：`readinessProbe` 和 `livenessProbe` 各自的作用是什么？如果数据库启动很慢，应该调整哪个探针的参数？

4. **Ingress 路由**：`/api/items` 请求是如何从 Ingress 路由到 API Service 的？`pathType: Prefix` 和 `Exact` 有什么区别？

5. **扩展性**：如果要将 API 的副本数从 2 扩展到 5，需要修改哪些资源？数据库能这样扩展吗？为什么？

---

## 清理步骤

```bash
# 删除整个 namespace（会删除其中所有资源）
kubectl delete namespace multi-service

# 或者逐个删除
kubectl delete -f ingress.yaml
kubectl delete -f web-deployment.yaml
kubectl delete -f api-deployment.yaml
kubectl delete -f postgres.yaml
kubectl delete -f postgres-config.yaml
kubectl delete -f postgres-secret.yaml

# 删除 kind 集群（如果不再需要）
kind delete cluster --name devops-lab

# 清理 /etc/hosts
sudo sed -i '/lab.local/d' /etc/hosts
```
