# 实验 04：从 Docker Compose 迁移到 ACK

> 预计用时：90 分钟

## 实验目标

- 理解 Docker Compose 与 Kubernetes 资源的对应关系
- 将一个完整的 `docker-compose.yaml` 应用（Web + API + DB + Redis）转换为 K8s 清单
- 在 ACK Serverless 集群上部署多服务应用
- 配置 ALB Ingress 实现多路径路由

---

## 前置条件

1. 已创建 ACK Serverless 集群并通过 `kubectl` 连接
2. 已安装 `kompose`（可选，用于辅助转换）：

```bash
# 安装 kompose
curl -L https://github.com/kubernetes/kompose/releases/latest/download/kompose-linux-amd64 -o /usr/local/bin/kompose
chmod +x /usr/local/bin/kompose
kompose version
```

3. 已有 ACR 镜像仓库，或可使用公共镜像

---

## 详细步骤

### 步骤 1：分析原始 docker-compose.yaml

以下是我们要迁移的 `docker-compose.yaml`：

```yaml
version: "3.8"

services:
  # 前端 Web 应用
  web:
    image: nginx:1.25-alpine
    ports:
      - "80:80"
    volumes:
      - ./nginx.conf:/etc/nginx/conf.d/default.conf
    depends_on:
      - api
    networks:
      - frontend

  # 后端 API 服务
  api:
    image: node:18-alpine
    command: >
      sh -c "echo '<h1>API Server Running</h1>' > /tmp/index.html &&
             npx -y http-server /tmp -p 3000"
    ports:
      - "3000:3000"
    environment:
      - DB_HOST=mysql
      - DB_PORT=3306
      - DB_NAME=appdb
      - DB_USER=appuser
      - DB_PASSWORD=secret123
      - REDIS_HOST=redis
      - REDIS_PORT=6379
      - REDIS_PASSWORD=redis123
    depends_on:
      - mysql
      - redis
    networks:
      - frontend
      - backend

  # MySQL 数据库
  mysql:
    image: mysql:8.0
    environment:
      - MYSQL_ROOT_PASSWORD=rootpass
      - MYSQL_DATABASE=appdb
      - MYSQL_USER=appuser
      - MYSQL_PASSWORD=secret123
    volumes:
      - mysql-data:/var/lib/mysql
    ports:
      - "3306:3306"
    networks:
      - backend

  # Redis 缓存
  redis:
    image: redis:7-alpine
    command: redis-server --requirepass redis123
    volumes:
      - redis-data:/data
    ports:
      - "6379:6379"
    networks:
      - backend

volumes:
  mysql-data:
  redis-data:

networks:
  frontend:
  backend:
```

**分析映射关系：**

| Docker Compose 概念 | Kubernetes 对应 |
|---------------------|----------------|
| `services` | Deployment + Service |
| `volumes` (named) | PersistentVolumeClaim |
| `environment` | ConfigMap / Secret / env |
| `networks` | Namespace + NetworkPolicy |
| `depends_on` | initContainer / readinessGate |
| `ports` | containerPort + Service port |
| `volumes` (bind mount) | ConfigMap / emptyDir |

### 步骤 2：创建 Namespace 和目录结构

```bash
kubectl create namespace compose-migration

# 创建项目目录
mkdir -p ~/compose-to-ack/{web,api,mysql,redis}
cd ~/compose-to-ack
```

### 步骤 3：转换 MySQL 服务

创建 `mysql/mysql-deployment.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mysql
  namespace: compose-migration
  labels:
    app: mysql
    tier: backend
spec:
  replicas: 1   # 数据库通常单副本，生产用托管 RDS
  selector:
    matchLabels:
      app: mysql
  strategy:
    type: Recreate  # 数据库不使用滚动更新
  template:
    metadata:
      labels:
        app: mysql
        tier: backend
    spec:
      containers:
      - name: mysql
        image: mysql:8.0
        ports:
        - containerPort: 3306
          name: mysql
        env:
        - name: MYSQL_ROOT_PASSWORD
          valueFrom:
            secretKeyRef:
              name: mysql-secret
              key: root-password
        - name: MYSQL_DATABASE
          valueFrom:
            configMapKeyRef:
              name: mysql-config
              key: database
        - name: MYSQL_USER
          valueFrom:
            configMapKeyRef:
              name: mysql-config
              key: username
        - name: MYSQL_PASSWORD
          valueFrom:
            secretKeyRef:
              name: mysql-secret
              key: password
        volumeMounts:
        - name: mysql-data
          mountPath: /var/lib/mysql
        resources:
          requests:
            cpu: 250m
            memory: 512Mi
          limits:
            cpu: 500m
            memory: 1Gi
        livenessProbe:
          exec:
            command:
            - mysqladmin
            - ping
            - -h
            - localhost
          initialDelaySeconds: 30
          periodSeconds: 10
        readinessProbe:
          exec:
            command:
            - mysqladmin
            - ping
            - -h
            - localhost
          initialDelaySeconds: 10
          periodSeconds: 5
      volumes:
      - name: mysql-data
        persistentVolumeClaim:
          claimName: mysql-pvc
```

创建 `mysql/mysql-service.yaml`：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: mysql
  namespace: compose-migration
  labels:
    app: mysql
    tier: backend
spec:
  selector:
    app: mysql
  ports:
  - port: 3306
    targetPort: 3306
  type: ClusterIP  # 内部服务，不暴露公网
```

创建 `mysql/mysql-pvc.yaml`：

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mysql-pvc
  namespace: compose-migration
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: alicloud-disk-essd
  resources:
    requests:
      storage: 20Gi
```

### 步骤 4：转换 Redis 服务

创建 `redis/redis-deployment.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: redis
  namespace: compose-migration
  labels:
    app: redis
    tier: backend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: redis
  template:
    metadata:
      labels:
        app: redis
        tier: backend
    spec:
      containers:
      - name: redis
        image: redis:7-alpine
        command: ["redis-server", "--requirepass", "$(REDIS_PASSWORD)"]
        env:
        - name: REDIS_PASSWORD
          valueFrom:
            secretKeyRef:
              name: redis-secret
              key: password
        ports:
        - containerPort: 6379
          name: redis
        volumeMounts:
        - name: redis-data
          mountPath: /data
        resources:
          requests:
            cpu: 100m
            memory: 128Mi
          limits:
            cpu: 250m
            memory: 256Mi
        livenessProbe:
          exec:
            command: ["redis-cli", "ping"]
          periodSeconds: 10
        readinessProbe:
          exec:
            command: ["redis-cli", "ping"]
          periodSeconds: 5
      volumes:
      - name: redis-data
        persistentVolumeClaim:
          claimName: redis-pvc
```

创建 `redis/redis-service.yaml`：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: redis
  namespace: compose-migration
  labels:
    app: redis
    tier: backend
spec:
  selector:
    app: redis
  ports:
  - port: 6379
    targetPort: 6379
  type: ClusterIP
```

创建 `redis/redis-pvc.yaml`：

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: redis-pvc
  namespace: compose-migration
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: alicloud-disk-essd
  resources:
    requests:
      storage: 10Gi
```

### 步骤 5：转换 API 服务

创建 `api/api-deployment.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: compose-migration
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
        image: node:18-alpine
        command:
        - sh
        - -c
        - |
          echo '<h1>API Server Running</h1>' > /tmp/index.html
          npx -y http-server /tmp -p 3000
        ports:
        - containerPort: 3000
          name: http
        envFrom:
        - configMapRef:
            name: api-config
        - secretRef:
            name: api-secret
        resources:
          requests:
            cpu: 100m
            memory: 128Mi
          limits:
            cpu: 250m
            memory: 256Mi
        livenessProbe:
          httpGet:
            path: /
            port: 3000
          initialDelaySeconds: 15
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /
            port: 3000
          initialDelaySeconds: 10
          periodSeconds: 5
```

创建 `api/api-service.yaml`：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: compose-migration
  labels:
    app: api
    tier: backend
spec:
  selector:
    app: api
  ports:
  - port: 3000
    targetPort: 3000
  type: ClusterIP
```

### 步骤 6：转换 Web（Nginx）服务

创建 `web/web-configmap.yaml`，将 `nginx.conf` 转为 ConfigMap：

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: nginx-config
  namespace: compose-migration
data:
  default.conf: |
    upstream api_backend {
      server api:3000;
    }

    server {
      listen 80;
      server_name _;

      location / {
        root /usr/share/nginx/html;
        index index.html;
      }

      location /api/ {
        proxy_pass http://api_backend/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
      }

      location /health {
        access_log off;
        return 200 'OK';
        add_header Content-Type text/plain;
      }
    }
```

创建 `web/web-deployment.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: compose-migration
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
        image: nginx:1.25-alpine
        ports:
        - containerPort: 80
          name: http
        volumeMounts:
        - name: nginx-config
          mountPath: /etc/nginx/conf.d
        resources:
          requests:
            cpu: 50m
            memory: 64Mi
          limits:
            cpu: 100m
            memory: 128Mi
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
      volumes:
      - name: nginx-config
        configMap:
          name: nginx-config
```

创建 `web/web-service.yaml`：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: compose-migration
  labels:
    app: web
    tier: frontend
spec:
  selector:
    app: web
  ports:
  - port: 80
    targetPort: 80
  type: ClusterIP
```

### 步骤 7：创建 ConfigMap 和 Secret

创建 `secrets.yaml`：

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: mysql-secret
  namespace: compose-migration
type: Opaque
stringData:
  root-password: "rootpass"
  password: "secret123"
---
apiVersion: v1
kind: Secret
metadata:
  name: redis-secret
  namespace: compose-migration
type: Opaque
stringData:
  password: "redis123"
---
apiVersion: v1
kind: Secret
metadata:
  name: api-secret
  namespace: compose-migration
type: Opaque
stringData:
  DB_PASSWORD: "secret123"
  REDIS_PASSWORD: "redis123"
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: mysql-config
  namespace: compose-migration
data:
  database: "appdb"
  username: "appuser"
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: api-config
  namespace: compose-migration
data:
  DB_HOST: "mysql"
  DB_PORT: "3306"
  DB_NAME: "appdb"
  DB_USER: "appuser"
  REDIS_HOST: "redis"
  REDIS_PORT: "6379"
```

### 步骤 8：创建 ALB Ingress（多路径路由）

创建 `ingress.yaml`：

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
  namespace: compose-migration
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/address-type: internet
    alb.ingress.kubernetes.io/vswitch-ids: "<vswitch-id-1>,<vswitch-id-2>"
spec:
  rules:
  - http:
      paths:
      # 前端页面
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web
            port:
              number: 80
      # API 路径
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: api
            port:
              number: 3000
```

> 将 `<vswitch-id-1>` 和 `<vswitch-id-2>` 替换为实际值。

### 步骤 9：部署所有资源

按依赖顺序部署（先数据库，再应用）：

```bash
# 1. 创建 Secret 和 ConfigMap
kubectl apply -f secrets.yaml

# 2. 部署 MySQL
kubectl apply -f mysql/mysql-pvc.yaml
kubectl apply -f mysql/mysql-deployment.yaml
kubectl apply -f mysql/mysql-service.yaml

# 3. 部署 Redis
kubectl apply -f redis/redis-pvc.yaml
kubectl apply -f redis/redis-deployment.yaml
kubectl apply -f redis/redis-service.yaml

# 4. 等待数据库就绪
kubectl wait --for=condition=ready pod -l app=mysql -n compose-migration --timeout=120s
kubectl wait --for=condition=ready pod -l app=redis -n compose-migration --timeout=60s

# 5. 部署 API
kubectl apply -f api/api-deployment.yaml
kubectl apply -f api/api-service.yaml

# 6. 部署 Web
kubectl apply -f web/web-configmap.yaml
kubectl apply -f web/web-deployment.yaml
kubectl apply -f web/web-service.yaml

# 7. 配置 Ingress
kubectl apply -f ingress.yaml
```

也可以使用 Kustomize 统一管理（可选）：

```bash
# 创建 kustomization.yaml
cat > kustomization.yaml << 'EOF'
namespace: compose-migration
resources:
  - secrets.yaml
  - mysql/mysql-pvc.yaml
  - mysql/mysql-deployment.yaml
  - mysql/mysql-service.yaml
  - redis/redis-pvc.yaml
  - redis/redis-deployment.yaml
  - redis/redis-service.yaml
  - api/api-deployment.yaml
  - api/api-service.yaml
  - web/web-configmap.yaml
  - web/web-deployment.yaml
  - web/web-service.yaml
  - ingress.yaml
EOF

# 一键部署
kubectl apply -k .
```

---

## 验证方法

```bash
# 1. 所有 Pod 运行正常
kubectl get pods -n compose-migration
# 期望: web, api, mysql, redis 的 Pod 均为 Running

# 2. 所有 Service 已创建
kubectl get svc -n compose-migration

# 3. PVC 已绑定
kubectl get pvc -n compose-migration

# 4. 测试 Ingress 路由
ALB_ADDR=$(kubectl get ingress app-ingress -n compose-migration \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')

# 访问前端
curl http://$ALB_ADDR/

# 访问 API
curl http://$ALB_ADDR/api

# 5. 验证服务间连通性
kubectl exec -it deploy/api -n compose-migration -- \
  wget -qO- http://mysql:3306 2>&1 || echo "MySQL port reachable (connection refused is expected)"

kubectl exec -it deploy/api -n compose-migration -- \
  sh -c 'echo PING | nc -w2 mysql 3306 && echo "MySQL reachable"'

# 6. 验证环境变量注入
kubectl exec deploy/api -n compose-migration -- env | grep -E "DB_|REDIS_"
```

---

## 思考题

1. **`docker-compose.yaml` 中的 `depends_on` 在 Kubernetes 中如何等价实现？** 为什么 K8s 不直接支持这个功能？
2. **Compose 的 `networks` 在 K8s 中用什么替代？** 如果需要实现类似的网络隔离，应该怎么做？
3. **`kompose convert` 工具生成的 YAML 有什么问题？** 为什么还需要手动调整？
4. **如果这个应用要上生产环境，哪些地方需要改进？** 至少列出 5 点。
5. **对比 Kustomize 和 Helm，在这个迁移场景中哪个更适合管理这些 YAML 文件？**

---

## 清理步骤

```bash
# 删除 Ingress（释放 ALB）
kubectl delete ingress app-ingress -n compose-migration

# 等待 ALB 释放后删除整个 Namespace
kubectl delete namespace compose-migration

# 确认 PVC 已删除（Namespace 删除会自动清理其中的 PVC）
kubectl get pvc -n compose-migration
# 应返回 No resources found 或 namespace not found

# 清理本地文件
rm -rf ~/compose-to-ack
```

> **注意**：删除 Namespace 会级联删除其中所有资源（Deployment、Service、PVC 等）。但在某些云环境中，PVC 对应的云盘可能需要额外确认才会释放，请在控制台检查。
