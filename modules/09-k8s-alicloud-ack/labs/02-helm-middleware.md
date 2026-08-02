# 实验 02：使用 Helm 部署中间件

> 预计用时：60 分钟

## 实验目标

- 掌握 Helm 的基本操作（repo add / install / upgrade / rollback）
- 使用 Helm 在 ACK 集群上部署 MySQL 和 Redis
- 通过自定义 `values.yaml` 配置持久化存储、资源限制、Service 类型
- 理解 Helm Release 的生命周期管理

---

## 前置条件

1. 已创建 ACK Serverless 集群并通过 `kubectl` 连接
2. 本地已安装 Helm 3.x：

```bash
# 验证安装
helm version
# 期望输出: version.BuildInfo{Version:"v3.x.x", ...}

# 如果未安装，参考 https://helm.sh/docs/intro/install/
# macOS:
brew install helm
# Linux:
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

3. ACK 集群已配置 StorageClass（Serverless 集群默认自带 `alicloud-disk-ssd`）：

```bash
kubectl get storageclass
# 应看到至少一个 StorageClass，如 alicloud-disk-ssd 或 alicloud-disk-efficiency
```

---

## 详细步骤

### 步骤 1：添加 Helm Chart 仓库

```bash
# 添加 Bitnami 仓库（包含 MySQL 和 Redis Chart）
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

# 验证
helm search repo bitnami/mysql
helm search repo bitnami/redis
```

### 步骤 2：查看默认 Values

在安装前，先了解 Chart 提供的可配置项：

```bash
# 查看 MySQL Chart 的默认 values
helm show values bitnami/mysql > mysql-default-values.yaml

# 查看 Redis Chart 的默认 values
helm show values bitnami/redis > redis-default-values.yaml
```

> 花 5 分钟浏览这两个文件，了解有哪些可配置项。这是使用 Helm 的关键技能。

### 步骤 3：创建 Namespace

```bash
kubectl create namespace middleware
```

### 步骤 4：自定义 MySQL values 并部署

创建文件 `mysql-values.yaml`：

```yaml
# MySQL 自定义配置
architecture: standalone

auth:
  rootPassword: "DevOps2024!"
  database: "appdb"
  username: "appuser"
  password: "AppUser2024!"

# 资源限制（ACK Serverless 会按此计费）
primary:
  resources:
    requests:
      cpu: 250m
      memory: 512Mi
    limits:
      cpu: 500m
      memory: 1Gi

  # 持久化存储
  persistence:
    enabled: true
    storageClass: "alicloud-disk-essd"
    size: 20Gi
    accessModes:
      - ReadWriteOnce

  # Service 配置
  service:
    type: ClusterIP
    port: 3306

  # 健康检查
  livenessProbe:
    enabled: true
    initialDelaySeconds: 30
    periodSeconds: 10
  readinessProbe:
    enabled: true
    initialDelaySeconds: 10
    periodSeconds: 5

  # 配置初始化 SQL（可选）
  initdbScripts:
    init.sql: |
      CREATE TABLE IF NOT EXISTS users (
        id INT AUTO_INCREMENT PRIMARY KEY,
        name VARCHAR(100) NOT NULL,
        email VARCHAR(200) NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
      INSERT INTO users (name, email) VALUES ('admin', 'admin@example.com');
```

安装 MySQL：

```bash
helm install my-mysql bitnami/mysql \
  --namespace middleware \
  --values mysql-values.yaml \
  --wait --timeout 5m
```

### 步骤 5：自定义 Redis values 并部署

创建文件 `redis-values.yaml`：

```yaml
# Redis 自定义配置
architecture: standalone

auth:
  enabled: true
  password: "Redis2024!"

# 资源限制
master:
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
    limits:
      cpu: 250m
      memory: 256Mi

  # 持久化存储
  persistence:
    enabled: true
    storageClass: "alicloud-disk-essd"
    size: 10Gi
    accessModes:
      - ReadWriteOnce

  # Service 配置
  service:
    type: ClusterIP
    port: 6379

  # Redis 配置参数
  configmap: |-
    maxmemory 200mb
    maxmemory-policy allkeys-lru
    appendonly yes
    save 60 1000
```

安装 Redis：

```bash
helm install my-redis bitnami/redis \
  --namespace middleware \
  --values redis-values.yaml \
  --wait --timeout 5m
```

### 步骤 6：验证部署状态

```bash
# 查看所有 Release
helm list -n middleware

# 查看 Pod 状态
kubectl get pods -n middleware

# 查看 PVC 是否绑定成功
kubectl get pvc -n middleware

# 查看 Service
kubectl get svc -n middleware
```

### 步骤 7：连接并测试 MySQL

```bash
# 获取 root 密码
export MYSQL_ROOT_PASSWORD=$(kubectl get secret my-mysql -n middleware \
  -o jsonpath="{.data.mysql-root-password}" | base64 -d)

# 通过 kubectl exec 连接 MySQL
kubectl exec -it my-mysql-0 -n middleware -- \
  mysql -u root -p"$MYSQL_ROOT_PASSWORD" -e "SHOW DATABASES; USE appdb; SELECT * FROM users;"
```

### 步骤 8：连接并测试 Redis

```bash
# 获取 Redis 密码
export REDIS_PASSWORD=$(kubectl get secret my-redis -n middleware \
  -o jsonpath="{.data.redis-password}" | base64 -d)

# 连接 Redis
kubectl exec -it my-redis-master-0 -n middleware -- \
  redis-cli -a "$REDIS_PASSWORD" PING
# 期望输出: PONG

# 测试读写
kubectl exec -it my-redis-master-0 -n middleware -- \
  redis-cli -a "$REDIS_PASSWORD" SET test-key "hello-ack"

kubectl exec -it my-redis-master-0 -n middleware -- \
  redis-cli -a "$REDIS_PASSWORD" GET test-key
# 期望输出: "hello-ack"
```

### 步骤 9：模拟升级与回滚

```bash
# 升级 MySQL 配置：修改 max_connections
cat >> mysql-values.yaml << 'EOF'

# 追加自定义配置
primary:
  extraFlags: "--max-connections=200"
EOF

# 执行升级
helm upgrade my-mysql bitnami/mysql \
  --namespace middleware \
  --values mysql-values.yaml

# 查看 Release 历史
helm history my-mysql -n middleware

# 如果升级有问题，回滚到上一版本
helm rollback my-mysql 1 -n middleware

# 确认回滚成功
helm history my-mysql -n middleware
```

---

## 验证方法

### 检查清单

```bash
# 1. 所有 Pod 处于 Running 状态
kubectl get pods -n middleware
# 期望：my-mysql-0 和 my-redis-master-0 均为 Running

# 2. PVC 已绑定
kubectl get pvc -n middleware
# 期望：STATUS 为 Bound

# 3. Helm Release 状态正常
helm list -n middleware
# 期望：STATUS 为 deployed

# 4. MySQL 可正常读写
kubectl exec -it my-mysql-0 -n middleware -- \
  mysql -u appuser -p"AppUser2024!" appdb -e "SELECT * FROM users;"

# 5. Redis 可正常读写
kubectl exec -it my-redis-master-0 -n middleware -- \
  redis-cli -a "Redis2024!" GET test-key
```

### 连通性测试

在集群内部署一个测试 Pod，验证 MySQL 和 Redis 可通过 Service 名称访问：

```bash
kubectl run test-pod --image=bitnami/mysql:latest -n middleware --rm -it --restart=Never -- \
  mysql -h my-mysql.middleware.svc.cluster.local -u appuser -p"AppUser2024!" appdb -e "SELECT 1;"
```

---

## 思考题

1. **ACK Serverless 环境中，PVC 使用的云盘类型对成本有什么影响？** 对比 ESSD PL0 和 PL1 的价格差异。
2. **Helm 的 `--wait` 参数做了什么？** 如果不加这个参数，后续部署步骤可能遇到什么问题？
3. **为什么 Redis 使用 `standalone` 而非 `replication` 架构？** 在生产环境中应该怎么选择？
4. **`helm upgrade` 和 `kubectl apply` 在更新策略上有什么本质区别？**
5. **如果删除 Helm Release 但不删除 PVC，数据会丢失吗？** 实际测试验证。

---

## 清理步骤

```bash
# 卸载 Helm Release
helm uninstall my-mysql -n middleware
helm uninstall my-redis -n middleware

# 确认 PVC 已清理（Helm uninstall 不会自动删除 PVC）
kubectl get pvc -n middleware

# 手动删除残留的 PVC
kubectl delete pvc --all -n middleware

# 删除 Namespace
kubectl delete namespace middleware

# 验证清理完成
kubectl get all,pvc -n middleware
# 应返回 No resources found
```

> **注意**：Helm uninstall 不会自动删除 PVC，这是为了防止数据误删。但在实验环境中，残留的 PVC 会持续产生云盘费用，务必手动清理。
