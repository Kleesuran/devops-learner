# Lab 03: StatefulSet 部署 MySQL

> 预计时间：60-90 分钟

## 实验目标

在本实验中，你将：
- 理解 StatefulSet 与 Deployment 的区别
- 使用 StatefulSet 部署 MySQL 主从架构
- 创建 PVC（PersistentVolumeClaim）实现数据持久化
- 配置 Headless Service 实现稳定的网络标识
- 模拟 Pod 故障，验证数据持久性和 Pod 恢复

---

## 前置条件

1. 运行中的 Kubernetes 集群（kind 或 minikube）
2. `kubectl` 已配置并能连接集群
3. 了解 PV、PVC、StorageClass 的基本概念（参考 Module 08 README 存储章节）

---

## 步骤 1: 理解 StatefulSet 特性

```
Deployment vs StatefulSet:

Deployment:
  Pod 名称：随机（如 app-5d8f7b6c4-xk9mz）
  启动顺序：无保证
  存储：所有 Pod 共享同一个 PVC（或不使用 PVC）
  适用：无状态应用（Web 服务器、API）

StatefulSet:
  Pod 名称：有序（如 mysql-0, mysql-1, mysql-2）
  启动顺序：严格按序（0 → 1 → 2）
  存储：每个 Pod 有独立的 PVC（mysql-data-0, mysql-data-1）
  适用：有状态应用（数据库、消息队列）
```

---

## 步骤 2: 创建 Headless Service

Headless Service（`clusterIP: None`）不分配虚拟 IP，而是直接返回所有 Pod 的 DNS 记录。

```bash
cat > mysql-headless-svc.yaml << 'EOF'
apiVersion: v1
kind: Service
metadata:
  name: mysql-headless
  labels:
    app: mysql
spec:
  type: ClusterIP
  clusterIP: None                    # Headless Service：不分配 ClusterIP
  selector:
    app: mysql
  ports:
    - port: 3306
      targetPort: 3306
      name: mysql
EOF

kubectl apply -f mysql-headless-svc.yaml
```

验证：

```bash
kubectl get svc mysql-headless
# 注意 CLUSTER-IP 列显示 "None"
```

---

## 步骤 3: 创建 Secret

```bash
kubectl create secret generic mysql-secret \
  --from-literal=MYSQL_ROOT_PASSWORD=rootpass-devops-lab \
  --from-literal=MYSQL_DATABASE=appdb \
  --from-literal=MYSQL_USER=appuser \
  --from-literal=MYSQL_PASSWORD=apppass-devops-lab
```

---

## 步骤 4: 创建 StatefulSet

```bash
cat > mysql-statefulset.yaml << 'EOF'
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: mysql
  labels:
    app: mysql
spec:
  serviceName: mysql-headless        # 关联 Headless Service
  replicas: 2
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
              name: mysql
          envFrom:
            - secretRef:
                name: mysql-secret
          resources:
            requests:
              cpu: 200m
              memory: 256Mi
            limits:
              cpu: 500m
              memory: 512Mi
          volumeMounts:
            - name: mysql-data
              mountPath: /var/lib/mysql
            - name: init-config
              mountPath: /etc/mysql/conf.d
          readinessProbe:
            exec:
              command:
                - mysqladmin
                - ping
                - -h
                - localhost
                - -u
                - root
                - -p$(MYSQL_ROOT_PASSWORD)
            initialDelaySeconds: 30
            periodSeconds: 10
            timeoutSeconds: 5
          livenessProbe:
            exec:
              command:
                - mysqladmin
                - ping
                - -h
                - localhost
                - -u
                - root
                - -p$(MYSQL_ROOT_PASSWORD)
            initialDelaySeconds: 60
            periodSeconds: 20
            timeoutSeconds: 5
      volumes:
        - name: init-config
          configMap:
            name: mysql-config
  # ==================== VolumeClaimTemplate ====================
  # StatefulSet 的核心：为每个 Pod 自动创建独立的 PVC
  volumeClaimTemplates:
    - metadata:
        name: mysql-data
      spec:
        accessModes: ["ReadWriteOnce"]
        resources:
          requests:
            storage: 1Gi
        # 使用默认 StorageClass
        # kind 默认提供 standard StorageClass
        # minikube 默认提供 standard StorageClass
EOF
```

---

## 步骤 5: 创建 ConfigMap（MySQL 配置）

```bash
cat > mysql-config.yaml << 'EOF'
apiVersion: v1
kind: ConfigMap
metadata:
  name: mysql-config
data:
  custom.cnf: |
    [mysqld]
    # 基础配置
    innodb_buffer_pool_size = 128M
    innodb_log_file_size = 48M
    max_connections = 100

    # 字符集
    character-set-server = utf8mb4
    collation-server = utf8mb4_unicode_ci

    # 日志
    slow_query_log = 1
    slow_query_log_file = /var/lib/mysql/slow.log
    long_query_time = 2

    # Binlog（用于主从复制）
    log_bin = 1
    server_id = 1
    binlog_format = ROW
EOF

kubectl apply -f mysql-config.yaml
```

---

## 步骤 6: 部署 StatefulSet

```bash
kubectl apply -f mysql-statefulset.yaml

# 观察 Pod 按序启动
kubectl get pods -l app=mysql -w
```

预期输出：

```
NAME    READY   STATUS    RESTARTS   AGE
mysql-0   0/1   ContainerCreating   0   5s
mysql-0   1/1   Running             0   35s
mysql-1   0/1   ContainerCreating   0   2s     ← mysql-0 Ready 后才启动
mysql-1   1/1   Running             0   40s
```

验证每个 Pod 有独立的 PVC：

```bash
kubectl get pvc -l app=mysql
# 预期：
# NAME           STATUS   VOLUME          CAPACITY   ACCESS MODES
# mysql-data-0   Bound    pvc-xxxxx       1Gi        RWO
# mysql-data-1   Bound    pvc-yyyyy       1Gi        RWO
```

---

## 步骤 7: 创建可访问的 Client Service

```bash
cat > mysql-client-svc.yaml << 'EOF'
apiVersion: v1
kind: Service
metadata:
  name: mysql-read
  labels:
    app: mysql
spec:
  type: ClusterIP
  selector:
    app: mysql
  ports:
    - port: 3306
      targetPort: 3306
EOF

kubectl apply -f mysql-client-svc.yaml
```

---

## 步骤 8: 验证数据持久性

### 8.1 写入测试数据

```bash
# 连接到 mysql-0
kubectl exec -it mysql-0 -- mysql -uroot -p"$MYSQL_ROOT_PASSWORD" << 'SQL'
CREATE DATABASE IF NOT EXISTS appdb;
USE appdb;

CREATE TABLE IF NOT EXISTS users (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  email VARCHAR(200) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO users (name, email) VALUES
  ('Alice', 'alice@example.com'),
  ('Bob', 'bob@example.com'),
  ('Charlie', 'charlie@example.com');

SELECT * FROM users;
SQL
```

### 8.2 验证 DNS 解析

```bash
# 在集群内验证 Headless Service 的 DNS
kubectl run dns-test --image=busybox:latest --rm -it --restart=Never -- \
  nslookup mysql-0.mysql-headless

# 预期输出包含：
# Name:   mysql-0.mysql-headless.default.svc.cluster.local
# Address: 10.244.x.x
```

---

## 步骤 9: 模拟 Pod 故障

### 9.1 删除 Pod 并验证恢复

```bash
# 记录 mysql-0 的 Pod UID
POD_UID_BEFORE=$(kubectl get pod mysql-0 -o jsonpath='{.metadata.uid}')
echo "Pod UID before: $POD_UID_BEFORE"

# 删除 mysql-0
kubectl delete pod mysql-0

# 观察 StatefulSet 自动重建
kubectl get pods -l app=mysql -w
```

预期行为：
- StatefulSet 控制器检测到 Pod 被删除
- 自动创建新的 `mysql-0`（同名）
- 新 Pod 挂载**同一个 PVC**（`mysql-data-0`）
- Pod 名称和存储都不变

### 9.2 验证数据仍然存在

```bash
# 等待新 Pod 就绪
kubectl wait --for=condition=ready pod/mysql-0 --timeout=120s

# 检查数据
kubectl exec mysql-0 -- mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "
USE appdb;
SELECT * FROM users;
"
# 预期：3 条记录全部保留
```

### 9.3 验证 PVC 未删除

```bash
kubectl get pvc -l app=mysql
# mysql-data-0 仍然存在，状态为 Bound
```

---

## 步骤 10: 模拟节点故障（高级）

```bash
# 查看 Pod 所在节点
kubectl get pods -l app=mysql -o wide

# 如果是多节点集群（minikube），可以模拟节点宕机
# 注意：kind 单节点无法模拟此场景

# 强制删除 Pod（模拟节点不可用）
kubectl delete pod mysql-0 --grace-period=0 --force

# 观察重新调度
kubectl get pods -l app=mysql -w

# 验证数据持久
kubectl wait --for=condition=ready pod/mysql-0 --timeout=120s
kubectl exec mysql-0 -- mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SELECT count(*) FROM appdb.users"
# 预期：3
```

---

## 验证方法

| 检查项 | 命令 | 预期结果 |
|---|---|---|
| Pod 按序启动 | `kubectl get pods -l app=mysql` | mysql-0 先 Ready，然后 mysql-1 |
| 独立 PVC | `kubectl get pvc` | 每个 Pod 有独立的 PVC |
| DNS 解析 | `nslookup mysql-0.mysql-headless` | 返回 Pod IP |
| Pod 删除后恢复 | 删除 Pod 后观察 | StatefulSet 重建同名 Pod |
| 数据持久 | 恢复后查询 | 数据完整保留 |
| PVC 保留 | 删除 Pod 后查看 | PVC 仍然存在 |

---

## 思考题

1. **Headless Service**：为什么 StatefulSet 必须关联一个 Headless Service？如果用普通的 ClusterIP Service 会怎样？

2. **PVC 生命周期**：删除 StatefulSet 时，PVC 会被自动删除吗？如何配置？为什么默认不删除？

3. **启动顺序**：StatefulSet 的 Pod 按 0→1→2 顺序启动，这在 MySQL 主从场景中有什么意义？

4. **扩展限制**：如果将 replicas 从 2 增加到 3，新 Pod（mysql-2）会自动创建新的 PVC 吗？如果缩减回 2，PVC 会被删除吗？

5. **生产环境**：在生产环境中部署 MySQL，还需要考虑哪些问题？（提示：备份、监控、高可用、主从复制）

---

## 清理步骤

```bash
# 1. 删除 StatefulSet
kubectl delete statefulset mysql

# 2. 手动删除 PVC（StatefulSet 不会自动删除 PVC）
kubectl delete pvc -l app=mysql

# 3. 删除 Service 和其他资源
kubectl delete svc mysql-headless mysql-read
kubectl delete secret mysql-secret
kubectl delete configmap mysql-config

# 4. 清理测试 Pod
kubectl delete pod dns-test --ignore-not-found

# 5. 如果不再需要，删除整个集群
# kind delete cluster --name devops-lab
```
