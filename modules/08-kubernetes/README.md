# Module 08: Kubernetes 核心

> 预计学习时间：12 天

## 学习目标

完成本模块后，你将能够：
- 理解 Kubernetes 架构（Control Plane + Worker Node）
- 使用 Pod、Deployment、Service、Ingress 部署应用
- 管理配置（ConfigMap、Secret）和存储（PV、PVC）
- 配置调度策略、自动扩缩容和 RBAC
- 在本地 kind/minikube 上运行完整的多服务应用
- 熟练使用 kubectl 进行日常运维和故障排查
- 理解并配置 DaemonSet、StatefulSet、Job、CronJob
- 掌握 K8s 网络模型和 NetworkPolicy
- 进行资源管理和故障排查

---

## 1. 架构概览

```
┌─────────────────── Control Plane ───────────────────┐
│                                                      │
│  ┌──────────┐  ┌──────────────┐  ┌───────────────┐  │
│  │ API      │  │ Scheduler    │  │ Controller    │  │
│  │ Server   │  │              │  │ Manager       │  │
│  └────┬─────┘  └──────┬───────┘  └───────┬───────┘  │
│       │               │                   │          │
│       └───────────┬───┴───────────────────┘          │
│                   │                                   │
│            ┌──────┴──────┐                            │
│            │   etcd      │  (集群状态存储)             │
│            └─────────────┘                            │
└──────────────────────────────────────────────────────┘

┌─────────────────── Worker Node ─────────────────────┐
│                                                      │
│  ┌──────────┐  ┌──────────┐  ┌──────────────────┐   │
│  │ kubelet  │  │ kube     │  │ Container        │   │
│  │          │  │ proxy    │  │ Runtime          │   │
│  │          │  │          │  │ (containerd)     │   │
│  └──────────┘  └──────────┘  └──────────────────┘   │
│                                                      │
│  ┌─────────┐ ┌─────────┐ ┌─────────┐               │
│  │  Pod    │ │  Pod    │ │  Pod    │               │
│  │┌──────┐│ │┌──────┐│ │┌──────┐│               │
│  ││Cont. ││ ││Cont. ││ ││Cont. ││               │
│  │└──────┘│ │└──────┘│ │└──────┘│               │
│  └─────────┘ └─────────┘ └─────────┘               │
└──────────────────────────────────────────────────────┘
```

**Control Plane 组件**：
- **API Server**：集群的统一入口，所有操作通过 REST API
- **etcd**：分布式 KV 存储，保存集群所有状态
- **Scheduler**：将 Pod 调度到合适的 Node
- **Controller Manager**：维护集群期望状态（Deployment Controller、Node Controller 等）

**Worker Node 组件**：
- **kubelet**：管理 Node 上的 Pod，与 API Server 通信
- **kube-proxy**：维护网络规则，实现 Service 的负载均衡
- **Container Runtime**：运行容器的软件（containerd、CRI-O）

**数据流**：
1. 用户通过 kubectl 发送请求到 API Server
2. API Server 将请求写入 etcd
3. Controller Manager 持续监控集群状态，确保实际状态与期望状态一致
4. Scheduler 监听未调度的 Pod，选择合适的 Node 绑定
5. 目标 Node 上的 kubelet 监听到 Pod 绑定事件，调用 Container Runtime 启动容器

---

## 2. Pod

### 2.1 基本 Pod

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: myapp
  labels:
    app: myapp
    version: v1
spec:
  containers:
    - name: myapp
      image: myapp:v1
      ports:
        - containerPort: 8080
      resources:
        requests:
          cpu: "100m"
          memory: "128Mi"
        limits:
          cpu: "500m"
          memory: "256Mi"
      livenessProbe:
        httpGet:
          path: /health
          port: 8080
        initialDelaySeconds: 10
        periodSeconds: 30
      readinessProbe:
        httpGet:
          path: /ready
          port: 8080
        initialDelaySeconds: 5
        periodSeconds: 10
```

### 2.2 多容器 Pod（Sidecar 模式）

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: app-with-sidecar
spec:
  containers:
    - name: app
      image: myapp:v1
      volumeMounts:
        - name: logs
          mountPath: /var/log/app

    - name: log-collector           # Sidecar: 日志收集
      image: fluent/fluentd:latest
      volumeMounts:
        - name: logs
          mountPath: /var/log/app
          readOnly: true

  volumes:
    - name: logs
      emptyDir: {}
```

### 2.3 Init Containers

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: app-with-init
spec:
  initContainers:
    - name: wait-for-db
      image: busybox
      command: ['sh', '-c', 'until nc -z db-svc 5432; do sleep 2; done']
    - name: init-data
      image: myapp:v1
      command: ['python', 'init-db.py']

  containers:
    - name: app
      image: myapp:v1
```

---

## 3. Deployment

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  replicas: 3
  selector:
    matchLabels:
      app: myapp
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1                    # 更新时最多多出 1 个 Pod
      maxUnavailable: 0              # 更新时不允许有 Pod 不可用
  template:
    metadata:
      labels:
        app: myapp
    spec:
      containers:
        - name: myapp
          image: myapp:v2
          ports:
            - containerPort: 8080
```

```bash
# 常用操作
kubectl rollout status deploy/myapp          # 查看部署状态
kubectl rollout history deploy/myapp         # 查看历史版本
kubectl rollout undo deploy/myapp            # 回滚到上一版本
kubectl rollout undo deploy/myapp --to-revision=2  # 回滚到指定版本
kubectl set image deploy/myapp myapp=myapp:v3       # 更新镜像
kubectl scale deploy/myapp --replicas=5             # 扩缩容
```

---

## 4. Service

```yaml
# ClusterIP（默认，集群内部访问）
apiVersion: v1
kind: Service
metadata:
  name: myapp-svc
spec:
  type: ClusterIP
  selector:
    app: myapp
  ports:
    - port: 80              # Service 端口
      targetPort: 8080      # Pod 容器端口

---
# NodePort（通过节点端口暴露）
apiVersion: v1
kind: Service
metadata:
  name: myapp-nodeport
spec:
  type: NodePort
  selector:
    app: myapp
  ports:
    - port: 80
      targetPort: 8080
      nodePort: 30080        # 节点端口范围 30000-32767

---
# LoadBalancer（云厂商负载均衡器）
apiVersion: v1
kind: Service
metadata:
  name: myapp-lb
spec:
  type: LoadBalancer
  selector:
    app: myapp
  ports:
    - port: 80
      targetPort: 8080
```

---

## 5. Ingress

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: myapp-ingress
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - app.example.com
      secretName: tls-secret
  rules:
    - host: app.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: myapp-svc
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

## 6. ConfigMap 和 Secret

```yaml
# ConfigMap
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
data:
  DATABASE_HOST: "db-svc"
  DATABASE_PORT: "5432"
  config.yaml: |
    log_level: info
    max_connections: 100

---
# Secret
apiVersion: v1
kind: Secret
metadata:
  name: app-secret
type: Opaque
data:
  # echo -n "mypassword" | base64
  DATABASE_PASSWORD: bXlwYXNzd29yZA==

---
# 在 Pod 中使用
apiVersion: v1
kind: Pod
metadata:
  name: myapp
spec:
  containers:
    - name: myapp
      image: myapp:v1
      env:
        - name: DB_HOST
          valueFrom:
            configMapKeyRef:
              name: app-config
              key: DATABASE_HOST
        - name: DB_PASSWORD
          valueFrom:
            secretKeyRef:
              name: app-secret
              key: DATABASE_PASSWORD
      volumeMounts:
        - name: config
          mountPath: /etc/app/config.yaml
          subPath: config.yaml
  volumes:
    - name: config
      configMap:
        name: app-config
```

---

## 7. 存储（PV / PVC / StorageClass）

```yaml
# PersistentVolume（由管理员创建或动态供给）
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv-data
spec:
  capacity:
    storage: 10Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: standard
  hostPath:
    path: /data/pv-data

---
# PersistentVolumeClaim（用户请求存储）
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-data
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 5Gi
  storageClassName: standard

---
# 在 Pod 中使用
apiVersion: v1
kind: Pod
metadata:
  name: myapp
spec:
  containers:
    - name: myapp
      image: myapp:v1
      volumeMounts:
        - name: data
          mountPath: /app/data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: pvc-data
```

---

## 8. 调度策略

```yaml
spec:
  # 节点选择器
  nodeSelector:
    disktype: ssd
    zone: cn-hangzhou-a

  # 亲和性（更灵活）
  affinity:
    podAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
        - labelSelector:
            matchExpressions:
              - key: app
                operator: In
                values: [cache]
          topologyKey: kubernetes.io/hostname
    podAntiAffinity:
      preferredDuringSchedulingIgnoredDuringExecution:
        - weight: 100
          podAffinityTerm:
            labelSelector:
              matchExpressions:
                - key: app
                  operator: In
                  values: [myapp]
            topologyKey: kubernetes.io/hostname

  # 污点和容忍
  tolerations:
    - key: "dedicated"
      operator: "Equal"
      value: "special-user"
      effect: "NoSchedule"
```

---

## 9. HPA 自动扩缩容

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: myapp-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: myapp
  minReplicas: 2
  maxReplicas: 10
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
    - type: Resource
      resource:
        name: memory
        target:
          type: Utilization
          averageUtilization: 80
```

```bash
kubectl top pods                        # 查看 Pod 资源使用
kubectl top nodes                       # 查看 Node 资源使用
kubectl get hpa                         # 查看 HPA 状态
```

---

## 10. RBAC

```yaml
# ServiceAccount
apiVersion: v1
kind: ServiceAccount
metadata:
  name: app-sa
  namespace: default

---
# Role（命名空间级别）
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: default
rules:
  - apiGroups: [""]
    resources: ["pods", "pods/log"]
    verbs: ["get", "list", "watch"]

---
# RoleBinding
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: read-pods
  namespace: default
subjects:
  - kind: ServiceAccount
    name: app-sa
    namespace: default
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
```

---

## 11. kubectl 深入

### 11.1 常用命令大全

```bash
# ==================== 资源查看 ====================
kubectl get pods                          # 查看 Pod
kubectl get pods -o wide                  # 查看 Pod（含 IP、Node 信息）
kubectl get pods -A                       # 查看所有 Namespace 的 Pod
kubectl get pods -l app=myapp             # 按标签筛选
kubectl get pods --field-selector=status.phase=Running  # 按字段筛选
kubectl get deploy,svc,pods               # 同时查看多种资源
kubectl get events --sort-by='.lastTimestamp'  # 按时间排序查看事件
kubectl get nodes -o wide                 # 查看节点信息

# ==================== 详细描述 ====================
kubectl describe pod myapp-xxx            # 查看 Pod 详情（含事件）
kubectl describe node node01              # 查看节点详情（含资源分配）
kubectl describe svc myapp-svc            # 查看 Service 详情

# ==================== 日志查看 ====================
kubectl logs myapp-xxx                    # 查看 Pod 日志
kubectl logs myapp-xxx -c sidecar         # 查看多容器 Pod 中指定容器的日志
kubectl logs myapp-xxx --previous         # 查看上一个容器实例的日志（排查 CrashLoopBackOff）
kubectl logs -f deploy/myapp              # 实时跟踪 Deployment 所有 Pod 的日志
kubectl logs myapp-xxx --tail=100         # 查看最后 100 行
kubectl logs myapp-xxx --since=1h         # 查看最近 1 小时的日志

# ==================== 执行命令 ====================
kubectl exec -it myapp-xxx -- /bin/sh           # 进入 Pod 的 Shell
kubectl exec -it myapp-xxx -c sidecar -- /bin/sh  # 进入指定容器
kubectl exec myapp-xxx -- cat /etc/resolv.conf   # 在 Pod 中执行命令

# ==================== 资源管理 ====================
kubectl apply -f pod.yaml                 # 创建/更新资源
kubectl delete pod myapp-xxx              # 删除资源
kubectl delete pod --all -n test          # 删除 Namespace 下所有 Pod
kubectl edit deploy myapp                 # 在线编辑资源
kubectl patch deploy myapp -p '{"spec":{"replicas":5}}'  # 补丁更新

# ==================== 调试 ====================
kubectl debug myapp-xxx --image=busybox -it  # 调试 Pod（添加临时容器）
kubectl debug node/node01 -it             # 调试节点
kubectl port-forward svc/myapp-svc 8080:80  # 端口转发到本地
kubectl port-forward pod/myapp-xxx 8080:8080  # 直接转发到 Pod
```

### 11.2 kubectl 输出格式化

```bash
# ==================== -o jsonpath ====================
# 获取所有 Pod 名称
kubectl get pods -o jsonpath='{.items[*].metadata.name}'

# 获取 Pod 名称和 IP（表格形式）
kubectl get pods -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.podIP}{"\n"}{end}'

# 获取所有容器的镜像名
kubectl get pods -A -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.image}{"\n"}{end}{end}'

# 获取 Pod 的 CPU 请求值
kubectl get pod myapp-xxx -o jsonpath='{.spec.containers[0].resources.requests.cpu}'

# 获取 Node 名称列表
kubectl get nodes -o jsonpath='{.items[*].metadata.name}'

# ==================== -o custom-columns ====================
# 自定义列显示 Pod 信息
kubectl get pods -o custom-columns=NAME:.metadata.name,STATUS:.status.phase,NODE:.spec.nodeName

# 显示容器资源限制
kubectl get pods -o custom-columns=\
NAME:.metadata.name,\
CPU-REQ:.spec.containers[0].resources.requests.cpu,\
CPU-LIM:.spec.containers[0].resources.limits.cpu,\
MEM-REQ:.spec.containers[0].resources.requests.memory,\
MEM-LIM:.spec.containers[0].resources.limits.memory

# ==================== -o json / -o yaml ====================
kubectl get pod myapp-xxx -o yaml         # 导出完整 YAML（含集群填充的默认值）
kubectl get pod myapp-xxx -o json         # 导出 JSON 格式

# ==================== 组合使用 ====================
# 找出所有没有设置 resource limits 的 Pod
kubectl get pods -A -o json | jq -r '
  .items[] | select(
    .spec.containers[].resources.limits == null
  ) | .metadata.namespace + "/" + .metadata.name'
```

### 11.3 kubectl debug 深入

```bash
# 场景 1: Pod 中没有 shell 或调试工具
# 使用 ephemeral container 注入调试工具
kubectl debug myapp-xxx -it --image=busybox --target=myapp

# 场景 2: Pod 启动失败，无法 exec 进入
# 创建一个相同配置但使用 busybox 镜像的调试 Pod
kubectl debug myapp-xxx --image=busybox --share-processes

# 场景 3: 需要调试节点
kubectl debug node/node01 -it --image=ubuntu
# 此时会在节点上启动一个特权 Pod，可以检查节点文件系统、网络等

# 场景 4: 使用 nsenter 进入已有 Pod 的命名空间
kubectl debug myapp-xxx -it --image=busybox
# 在 debug 容器中：
nsenter -t 1 -n curl localhost:8080/health   # 使用目标 Pod 的网络命名空间

# 场景 5: 网络调试
kubectl run debug-pod --rm -it --image=nicolaka/netshoot -- /bin/bash
# 在 netshoot Pod 中：
curl -v http://myapp-svc:80               # 测试 Service 连通性
nslookup myapp-svc                         # 测试 DNS 解析
tcpdump -i any port 8080                   # 抓包分析
```

---

## 12. Namespace 和 ResourceQuota

### 12.1 Namespace 基础

```bash
# 创建 Namespace
kubectl create namespace dev
kubectl create namespace staging
kubectl create namespace production

# 设置默认 Namespace
kubectl config set-context --current --namespace=dev

# 查看各 Namespace 的资源
kubectl get pods -n dev
kubectl get pods -n staging
kubectl get all -A                       # 所有 Namespace 的所有资源
```

Namespace 的作用：
- **资源隔离**：不同团队/环境使用不同 Namespace
- **RBAC 作用域**：Role 绑定到特定 Namespace
- **资源配额**：限制 Namespace 的资源使用量
- **网络隔离**：配合 NetworkPolicy 实现跨 Namespace 网络隔离

### 12.2 ResourceQuota（资源配额管理）

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: dev-quota
  namespace: dev
spec:
  hard:
    # 资源总量限制
    requests.cpu: "4"
    requests.memory: "8Gi"
    limits.cpu: "8"
    limits.memory: "16Gi"

    # 对象数量限制
    pods: "20"
    services: "10"
    secrets: "20"
    configmaps: "20"
    persistentvolumeclaims: "10"
    replicationcontrollers: "0"     # 禁止使用 RC

    # 限定 StorageClass 的存储总量
    standard.storageclass.storage.k8s.io/requests.storage: "50Gi"
```

```bash
# 查看配额使用情况
kubectl describe resourcequota dev-quota -n dev

# 输出示例：
# Name:            dev-quota
# Namespace:       dev
# Resource         Used   Hard
# --------         ----   ----
# pods             5      20
# requests.cpu     1500m  4
# requests.memory  3Gi    8Gi
# limits.cpu       3      8
# limits.memory    6Gi    16Gi
```

### 12.3 LimitRange（默认资源限制）

LimitRange 为 Namespace 中的容器设置默认的资源请求和限制：

```yaml
apiVersion: v1
kind: LimitRange
metadata:
  name: default-limits
  namespace: dev
spec:
  limits:
    - type: Container
      default:                    # 默认 limits
        cpu: "500m"
        memory: "256Mi"
      defaultRequest:             # 默认 requests
        cpu: "100m"
        memory: "128Mi"
      max:                        # 单个容器最大限制
        cpu: "2"
        memory: "1Gi"
      min:                        # 单个容器最小请求
        cpu: "50m"
        memory: "64Mi"
    - type: Pod
      max:
        cpu: "4"
        memory: "2Gi"
    - type: PersistentVolumeClaim
      max:
        storage: "20Gi"
      min:
        storage: "1Gi"
```

**最佳实践**：
- 为每个 Namespace 都设置 LimitRange，防止某个 Pod 消耗过多资源
- ResourceQuota 限制总量，LimitRange 限制单个资源，两者配合使用
- 生产环境中，建议 LimitRange 的 default 值略高于应用实际需求

---

## 13. DaemonSet

### 13.1 什么是 DaemonSet

DaemonSet 确保每个 Node 上运行一个 Pod 副本。当新 Node 加入集群时，DaemonSet 会自动在上面部署 Pod；当 Node 被移除时，对应的 Pod 也会被回收。

典型用途：
- **日志采集**：Fluentd、Filebeat — 采集每个节点上的容器日志
- **监控 Agent**：Prometheus Node Exporter、Datadog Agent — 采集节点指标
- **网络插件**：Calico、Flannel — 每个节点都需要运行网络代理
- **存储插件**：Ceph、GlusterFS — 每个节点上的存储守护进程

### 13.2 日志采集 DaemonSet 示例

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: filebeat
  namespace: kube-logging
  labels:
    app: filebeat
spec:
  selector:
    matchLabels:
      app: filebeat
  template:
    metadata:
      labels:
        app: filebeat
    spec:
      serviceAccountName: filebeat
      terminationGracePeriodSeconds: 30
      containers:
        - name: filebeat
          image: docker.elastic.co/beats/filebeat:8.12.0
          args: ["-c", "/etc/filebeat.yml", "-e"]
          env:
            - name: NODE_NAME
              valueFrom:
                fieldRef:
                  fieldPath: spec.nodeName
          volumeMounts:
            - name: config
              mountPath: /etc/filebeat.yml
              subPath: filebeat.yml
            - name: varlog
              mountPath: /var/log
              readOnly: true
            - name: varlibdockercontainers
              mountPath: /var/lib/docker/containers
              readOnly: true
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "300m"
              memory: "256Mi"
      volumes:
        - name: config
          configMap:
            name: filebeat-config
        - name: varlog
          hostPath:
            path: /var/log
        - name: varlibdockercontainers
          hostPath:
            path: /var/lib/docker/containers
```

### 13.3 监控 Agent DaemonSet 示例

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-exporter
  namespace: monitoring
spec:
  selector:
    matchLabels:
      app: node-exporter
  template:
    metadata:
      labels:
        app: node-exporter
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "9100"
    spec:
      hostPID: true
      hostNetwork: true
      tolerations:
        - operator: Exists           # 在所有节点上运行，包括 master
      containers:
        - name: node-exporter
          image: prom/node-exporter:v1.7.0
          args:
            - '--path.procfs=/host/proc'
            - '--path.sysfs=/host/sys'
            - '--path.rootfs=/host/root'
            - '--no-collector.wifi'
          ports:
            - containerPort: 9100
              hostPort: 9100
          volumeMounts:
            - name: proc
              mountPath: /host/proc
              readOnly: true
            - name: sys
              mountPath: /host/sys
              readOnly: true
            - name: root
              mountPath: /host/root
              readOnly: true
              mountPropagation: HostToContainer
          resources:
            requests:
              cpu: "50m"
              memory: "64Mi"
            limits:
              cpu: "200m"
              memory: "128Mi"
      volumes:
        - name: proc
          hostPath:
            path: /proc
        - name: sys
          hostPath:
            path: /sys
        - name: root
          hostPath:
            path: /
```

---

## 14. StatefulSet

### 14.1 StatefulSet vs Deployment

| 特性 | Deployment | StatefulSet |
|------|-----------|-------------|
| Pod 标识 | 随机后缀 (myapp-5d8f7b) | 有序编号 (myapp-0, myapp-1) |
| 网络标识 | 不稳定 | 稳定的 DNS 名 (myapp-0.svc-name) |
| 存储 | 所有 Pod 共享同一个 PVC | 每个 Pod 有独立的 PVC |
| 启停顺序 | 无序 | 有序（顺序启动、逆序停止） |
| 适用场景 | 无状态应用 | 有状态应用（数据库、消息队列） |

### 14.2 StatefulSet 基本结构

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: mysql
spec:
  serviceName: mysql-headless       # 必须关联一个 Headless Service
  replicas: 3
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
                  key: root-password
          volumeMounts:
            - name: mysql-data
              mountPath: /var/lib/mysql
  volumeClaimTemplates:             # 每个 Pod 自动创建独立的 PVC
    - metadata:
        name: mysql-data
      spec:
        accessModes: ["ReadWriteOnce"]
        resources:
          requests:
            storage: 10Gi
        storageClassName: alicloud-disk-ssd

---
# Headless Service（必须，为每个 Pod 提供稳定的 DNS 名）
apiVersion: v1
kind: Service
metadata:
  name: mysql-headless
spec:
  clusterIP: None                   # Headless Service
  selector:
    app: mysql
  ports:
    - port: 3306

---
# 普通 Service（用于客户端连接）
apiVersion: v1
kind: Service
metadata:
  name: mysql
spec:
  type: ClusterIP
  selector:
    app: mysql
  ports:
    - port: 3306
```

**DNS 解析**：
- `mysql-0.mysql-headless.default.svc.cluster.local` → mysql-0 Pod IP
- `mysql-1.mysql-headless.default.svc.cluster.local` → mysql-1 Pod IP
- `mysql.default.svc.cluster.local` → 负载均衡到所有 MySQL Pod

### 14.3 部署 Redis 集群示例

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: redis-cluster
spec:
  serviceName: redis-cluster-headless
  replicas: 6                       # 3 主 + 3 从
  selector:
    matchLabels:
      app: redis-cluster
  template:
    metadata:
      labels:
        app: redis-cluster
    spec:
      containers:
        - name: redis
          image: redis:7.2
          ports:
            - containerPort: 6379
              name: client
            - containerPort: 16379
              name: gossip
          command: ["redis-cli"]
          args:
            - "--cluster"
            - "create"
            - "--replicas"
            - "1"
            - "redis-cluster-0.redis-cluster-headless:6379"
            - "redis-cluster-1.redis-cluster-headless:6379"
            - "redis-cluster-2.redis-cluster-headless:6379"
            - "redis-cluster-3.redis-cluster-headless:6379"
            - "redis-cluster-4.redis-cluster-headless:6379"
            - "redis-cluster-5.redis-cluster-headless:6379"
          volumeMounts:
            - name: redis-data
              mountPath: /data
  volumeClaimTemplates:
    - metadata:
        name: redis-data
      spec:
        accessModes: ["ReadWriteOnce"]
        resources:
          requests:
            storage: 5Gi
```

### 14.4 StatefulSet 操作

```bash
# 扩缩容（注意：缩容时从最大序号开始逐个删除）
kubectl scale statefulset mysql --replicas=5

# 滚动更新策略
# OnDelete: 手动删除 Pod 才会用新模板重建
# RollingUpdate: 自动逐个更新（默认）
kubectl patch statefulset mysql -p '{"spec":{"updateStrategy":{"type":"RollingUpdate","rollingUpdate":{"partition":2}}}}'
# partition=2 表示只更新序号 >= 2 的 Pod（即 mysql-2, mysql-3, mysql-4）

# 强制重新创建 Pod（保留 PVC 数据）
kubectl delete pod mysql-0           # 删除后会用相同序号和 PVC 重建
```

---

## 15. Job 和 CronJob

### 15.1 Job（批处理任务）

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: data-migration
spec:
  completions: 1                    # 需要成功完成 1 次
  parallelism: 1                    # 并行运行的 Pod 数
  backoffLimit: 3                   # 失败重试次数
  activeDeadlineSeconds: 600        # 超时时间（秒）
  template:
    spec:
      containers:
        - name: migration
          image: myapp:v2
          command: ["python", "migrate.py"]
          env:
            - name: DB_HOST
              value: "mysql-0.mysql-headless"
      restartPolicy: OnFailure       # Job 必须使用 OnFailure 或 Never
```

```bash
kubectl get jobs                     # 查看 Job 状态
kubectl logs job/data-migration      # 查看 Job 日志
kubectl delete job data-migration    # 删除 Job（同时删除关联的 Pod）
```

**并行处理模式**：

```yaml
# 队列模式：每个 Pod 处理队列中的一项
apiVersion: batch/v1
kind: Job
metadata:
  name: queue-worker
spec:
  completions: 8                    # 总共处理 8 项
  parallelism: 4                    # 同时运行 4 个 Pod
  template:
    spec:
      containers:
        - name: worker
          image: myapp:v1
          command: ["python", "process-item.py"]
      restartPolicy: OnFailure
```

### 15.2 CronJob（定时任务）

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: db-backup
spec:
  schedule: "0 2 * * *"            # 每天凌晨 2 点
  concurrencyPolicy: Forbid         # 禁止并发执行
  successfulJobsHistoryLimit: 3     # 保留最近 3 次成功记录
  failedJobsHistoryLimit: 5         # 保留最近 5 次失败记录
  startingDeadlineSeconds: 200      # 错过执行时间的容忍窗口
  jobTemplate:
    spec:
      backoffLimit: 2
      template:
        spec:
          containers:
            - name: backup
              image: mysql:8.0
              command:
                - /bin/sh
                - -c
                - |
                  mysqldump -h mysql-0.mysql-headless \
                    -u root -p$MYSQL_PASSWORD \
                    --all-databases | gzip > /backup/db-$(date +%Y%m%d).sql.gz
              env:
                - name: MYSQL_PASSWORD
                  valueFrom:
                    secretKeyRef:
                      name: mysql-secret
                      key: root-password
              volumeMounts:
                - name: backup-storage
                  mountPath: /backup
          volumes:
            - name: backup-storage
              persistentVolumeClaim:
                claimName: backup-pvc
          restartPolicy: OnFailure
```

```yaml
# 定时清理过期数据
apiVersion: batch/v1
kind: CronJob
metadata:
  name: cleanup-expired-data
spec:
  schedule: "0 3 * * 0"            # 每周日凌晨 3 点
  jobTemplate:
    spec:
      template:
        spec:
          containers:
            - name: cleanup
              image: myapp:v1
              command: ["python", "cleanup.py", "--days=30"]
          restartPolicy: OnFailure
```

**CronJob schedule 语法**：
```
┌───────────── 分钟 (0 - 59)
│ ┌───────────── 小时 (0 - 23)
│ │ ┌───────────── 日 (1 - 31)
│ │ │ ┌───────────── 月 (1 - 12)
│ │ │ │ ┌───────────── 星期 (0 - 6) (0=周日)
│ │ │ │ │
* * * * *

常用示例：
*/5 * * * *       每 5 分钟
0 */2 * * *       每 2 小时
0 0 * * *         每天午夜
0 8 * * 1-5       工作日早上 8 点
```

---

## 16. K8s 网络模型深入

### 16.1 Pod 网络基本要求

Kubernetes 对网络模型有三个核心要求：
1. **Pod 间通信**：所有 Pod 无需 NAT 即可互相通信
2. **Node 与 Pod 通信**：节点上的代理可以与该节点上的所有 Pod 通信
3. **Pod 自我感知**：Pod 能感知到自己的公网 IP（通过外部视角）

这意味着 K8s 集群内部是一个扁平的网络，每个 Pod 都有独立的 IP。

### 16.2 CNI 插件概念

CNI（Container Network Interface）是 K8s 的网络标准接口。常见的 CNI 插件：

| 插件 | 特点 | 适用场景 |
|------|------|----------|
| Flannel | 简单，VXLAN overlay | 小型集群，学习用 |
| Calico | 高性能，支持 NetworkPolicy | 生产环境首选 |
| Cilium | 基于 eBPF，高性能 | 大规模集群，需要高级安全策略 |
| Weave | 自动发现，加密通信 | 多集群互联 |

```bash
# kind 集群默认使用 kindnet CNI
# 安装 Calico（生产环境推荐）
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.0/manifests/calico.yaml

# 验证 CNI 插件状态
kubectl get pods -n kube-system -l k8s-app=calico-node
```

### 16.3 NetworkPolicy 网络策略

默认情况下，K8s 中所有 Pod 之间是完全互通的。NetworkPolicy 用于限制 Pod 的网络访问。

```yaml
# 示例 1: 只允许特定 Namespace 的 Pod 访问
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow-frontend
  namespace: production
spec:
  podSelector:
    matchLabels:
      app: api-server              # 策略应用于 api-server Pod
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app: frontend         # 只允许同 Namespace 的 frontend Pod
      ports:
        - port: 8080

---
# 示例 2: 允许来自特定 Namespace 的流量
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-allow-app
  namespace: production
spec:
  podSelector:
    matchLabels:
      app: database
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              name: production      # 允许 production Namespace
          podSelector:
            matchLabels:
              app: api-server       # 且标签为 api-server 的 Pod
      ports:
        - port: 5432

---
# 示例 3: 限制出站流量（白名单模式）
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: restrict-egress
  namespace: production
spec:
  podSelector:
    matchLabels:
      app: api-server
  policyTypes:
    - Egress
  egress:
    # 允许访问数据库
    - to:
        - podSelector:
            matchLabels:
              app: database
      ports:
        - port: 5432
    # 允许 DNS 查询
    - to:
        - namespaceSelector: {}
      ports:
        - port: 53
          protocol: UDP
        - port: 53
          protocol: TCP

---
# 示例 4: 默认拒绝所有入站流量（配合其他策略使用）
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: production
spec:
  podSelector: {}                  # 匹配所有 Pod
  policyTypes:
    - Ingress
  # 没有 ingress 规则 = 拒绝所有入站
```

**注意**：NetworkPolicy 需要 CNI 插件支持（Calico、Cilium 支持，Flannel 不支持）。

---

## 17. 常见故障排查

### 17.1 排查流程总览

```
Pod 异常
├── Pending（无法调度）
│   ├── 资源不足 → 检查 requests vs 节点可用资源
│   ├── nodeSelector/affinity 不匹配 → 检查节点标签
│   ├── PVC 未绑定 → 检查 PV 和 StorageClass
│   └── 污点未容忍 → 检查 tolerations
├── CrashLoopBackOff（反复崩溃）
│   ├── 应用启动失败 → 查看日志 kubectl logs --previous
│   ├── 配置错误 → 检查 ConfigMap/Secret
│   └── 健康检查失败 → 检查探针配置
├── ImagePullBackOff（镜像拉取失败）
│   ├── 镜像名/Tag 错误 → 检查镜像地址
│   ├── 认证失败 → 检查 imagePullSecrets
│   └── 网络不通 → 检查节点到镜像仓库的连通性
├── OOMKilled（内存溢出）
│   ├── limits 设置过低 → 调高 memory limits
│   └── 应用内存泄漏 → 分析应用内存使用
└── Running 但不 Ready
    ├── readinessProbe 失败 → 检查应用就绪状态
    └── 依赖服务不可用 → 检查上游服务
```

### 17.2 Pod 启动失败排查

```bash
# 第一步：查看 Pod 状态和事件
kubectl describe pod myapp-xxx

# 关注 Events 部分：
# Warning  FailedScheduling  没有可用节点
# Warning  FailedMount        挂载卷失败
# Warning  FailedCreate       创建容器失败

# 第二步：查看 Pod 日志
kubectl logs myapp-xxx                    # 当前容器日志
kubectl logs myapp-xxx --previous         # 上一个崩溃容器的日志

# 第三步：进入容器检查
kubectl exec -it myapp-xxx -- /bin/sh
# 检查配置文件、网络连接、环境变量等
```

### 17.3 CrashLoopBackOff 排查

```bash
# 查看崩溃日志
kubectl logs myapp-xxx --previous

# 常见原因：
# 1. 应用配置错误
#    - 检查 ConfigMap/Secret 是否正确挂载
#    - 检查环境变量是否正确注入

# 2. 依赖服务不可用
#    - 数据库连接失败
#    - Redis 连接超时
kubectl exec -it myapp-xxx -- nc -zv db-svc 5432

# 3. 健康检查配置不当
#    - initialDelaySeconds 太短，应用还没启动就被 kill
#    - 解决方法：增大 initialDelaySeconds

# 4. 启动命令错误
#    - 检查 command/args 是否正确
#    - 检查 ENTRYPOINT 和 CMD 的区别
```

### 17.4 ImagePullBackOff 排查

```bash
# 查看具体错误
kubectl describe pod myapp-xxx | grep -A 5 Events

# 常见错误：
# ErrImagePull: rpc error: code = Unknown desc = Error response from daemon: manifest for xxx not found
# → 镜像名或 Tag 错误

# Failed to pull image: unauthorized: authentication required
# → 需要配置 imagePullSecrets

# 解决方法：
# 1. 确认镜像名和 Tag 正确
kubectl run test --image=<your-image> --rm -it --restart=Never --image-pull-policy=Always

# 2. 配置镜像仓库认证
kubectl create secret docker-registry acr-secret \
  --docker-server=registry.cn-hangzhou.aliyuncs.com \
  --docker-username=<username> \
  --docker-password=<password>

# 3. 在 Pod 中引用 secret
# spec.template.spec.imagePullSecrets:
#   - name: acr-secret
```

### 17.5 OOMKilled 排查

```bash
# 确认 OOMKilled
kubectl describe pod myapp-xxx | grep -i oom
# Last State: Terminated
#   Reason: OOMKilled
#   Exit Code: 137

# 查看当前内存限制
kubectl get pod myapp-xxx -o jsonpath='{.spec.containers[0].resources.limits.memory}'

# 监控内存使用
kubectl top pod myapp-xxx

# 解决方法：
# 1. 调高 memory limits
kubectl patch deploy myapp -p '{"spec":{"template":{"spec":{"containers":[{"name":"myapp","resources":{"limits":{"memory":"512Mi"}}}]}}}}'

# 2. 分析应用内存使用（进入容器）
kubectl exec -it myapp-xxx -- cat /sys/fs/cgroup/memory/memory.usage_in_bytes
kubectl exec -it myapp-xxx -- cat /sys/fs/cgroup/memory/memory.limit_in_bytes

# 3. 如果是 Java 应用，调整 JVM 堆内存
# -Xmx 应该设置为 memory limits 的 75% 左右
```

### 17.6 网络不通排查

```bash
# 排查流程：

# 1. DNS 解析是否正常
kubectl exec -it myapp-xxx -- nslookup db-svc
kubectl exec -it myapp-xxx -- nslookup db-svc.default.svc.cluster.local

# 如果 DNS 失败，检查 CoreDNS
kubectl get pods -n kube-system -l k8s-app=kube-dns
kubectl logs -n kube-system deployment/coredns

# 2. Service 是否有 Endpoints
kubectl get endpoints db-svc
# 如果为空，说明没有匹配的 Pod（检查 label selector）

# 3. Pod 间网络连通性
kubectl exec -it myapp-xxx -- curl -v http://db-svc:5432
kubectl exec -it myapp-xxx -- nc -zv db-svc 5432

# 4. 检查 kube-proxy 是否正常
kubectl get pods -n kube-system -l k8s-app=kube-proxy
kubectl logs -n kube-system ds/kube-proxy

# 5. 检查 NetworkPolicy 是否阻止了流量
kubectl get networkpolicy -A
kubectl describe networkpolicy <name>

# 6. 使用 debug Pod 做网络测试
kubectl run net-debug --rm -it --image=nicolaka/netshoot -- /bin/bash
# 在 net-debug 中：
# curl -v http://<service>:<port>
# tcpdump -i any -nn port <port>
# conntrack -L
```

---

## 18. 资源管理深入

### 18.1 QoS 等级

Kubernetes 根据 Pod 的资源配置自动分配 QoS（Quality of Service）等级：

| QoS 等级 | 条件 | 优先级 | 被驱逐概率 |
|----------|------|--------|-----------|
| Guaranteed | 所有容器都设置了 requests 和 limits，且 requests = limits | 最高 | 最低 |
| Burstable | 至少一个容器设置了 requests 或 limits，但不满足 Guaranteed | 中等 | 中等 |
| BestEffort | 没有设置任何 requests 和 limits | 最低 | 最高 |

```yaml
# Guaranteed: requests = limits
resources:
  requests:
    cpu: "500m"
    memory: "256Mi"
  limits:
    cpu: "500m"           # 与 requests 相同
    memory: "256Mi"       # 与 requests 相同

# Burstable: requests < limits 或只设置了部分
resources:
  requests:
    cpu: "100m"
    memory: "128Mi"
  limits:
    cpu: "500m"           # limits > requests
    memory: "256Mi"

# BestEffort: 不设置任何资源
# resources: {}
```

**节点资源不足时的驱逐顺序**：BestEffort → Burstable → Guaranteed

### 18.2 requests vs limits 最佳实践

```yaml
# 推荐配置模式：

# Web 应用（CPU 密集型）
resources:
  requests:
    cpu: "250m"           # 保证能调度到合适的节点
    memory: "256Mi"
  limits:
    cpu: "1000m"          # 允许突发使用更多 CPU
    memory: "512Mi"       # 内存 limits 不要设太高，防止 OOM

# 数据库（需要稳定资源）
resources:
  requests:
    cpu: "1000m"
    memory: "2Gi"
  limits:
    cpu: "1000m"          # requests = limits → Guaranteed
    memory: "2Gi"

# 批处理任务（可以等待资源）
resources:
  requests:
    cpu: "100m"           # 低 requests，更容易调度
    memory: "128Mi"
  limits:
    cpu: "2000m"          # 高 limits，有空时快速完成
    memory: "512Mi"
```

**最佳实践总结**：
1. **始终设置 requests**：没有 requests 的 Pod 是 BestEffort，随时可能被驱逐
2. **CPU limits 可以设高**：CPU 是可压缩资源，超限时只是降速
3. **Memory limits 要谨慎**：内存是不可压缩资源，超限直接 OOMKill
4. **数据库类应用使用 Guaranteed**：requests = limits，确保资源稳定
5. **根据实际监控数据调整**：先观察一周的资源使用，再设置合理值

### 18.3 节点资源分配查看

```bash
# 查看节点资源分配情况
kubectl describe node node01 | grep -A 20 "Allocated resources"

# 输出示例：
# Allocated resources:
#   (Total limits may be over 100 percent, i.e., overcommitted.)
#   Resource           Requests    Limits
#   --------           --------    ------
#   cpu                2100m (52%) 4200m (105%)
#   memory             4Gi (50%)   8Gi (100%)

# 查看各 Pod 的资源占用
kubectl get pods -A -o custom-columns=\
NAME:.metadata.name,\
NAMESPACE:.metadata.namespace,\
CPU-REQ:.spec.containers[*].resources.requests.cpu,\
MEM-REQ:.spec.containers[*].resources.requests.memory,\
CPU-LIM:.spec.containers[*].resources.limits.cpu,\
MEM-LIM:.spec.containers[*].resources.limits.memory
```

---

## 19. 实战模式

### 19.1 配置热更新

ConfigMap/Secret 更新后，Pod 中的配置不会自动更新。以下是几种实现配置热更新的方案：

```yaml
# 方案 1: 使用 Volume 挂载（支持自动更新，但有延迟）
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  template:
    spec:
      containers:
        - name: myapp
          image: myapp:v1
          volumeMounts:
            - name: config
              mountPath: /etc/config
              # 注意：使用 subPath 时不会自动更新！
              # subPath: config.yaml    ← 不要使用
      volumes:
        - name: config
          configMap:
            name: app-config
            # 配置文件会以 symlink 方式挂载，更新后会自动刷新
            # 默认同步周期约 60 秒

# 方案 2: 使用 Stakater Reloader（推荐）
# 安装 Reloader
# helm install reloader stakater/reloader

apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
  annotations:
    reloader.stakater.com/auto: "true"  # 自动监听 ConfigMap/Secret 变化
spec:
  template:
    spec:
      containers:
        - name: myapp
          image: myapp:v1
          envFrom:
            - configMapRef:
                name: app-config
# 当 app-config 更新时，Reloader 会自动触发 Pod 滚动更新

# 方案 3: 应用自身支持配置重载
# Spring Boot: /actuator/refresh
# Nginx: nginx -s reload
# 配合 Volume 挂载方式，应用定期检查配置文件变化
```

### 19.2 优雅关闭（preStop Hook）

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  template:
    spec:
      terminationGracePeriodSeconds: 60    # 总的优雅时间
      containers:
        - name: myapp
          image: myapp:v1
          lifecycle:
            preStop:
              exec:
                command:
                  - /bin/sh
                  - -c
                  - |
                    # 1. 从负载均衡中摘除（等待已有请求处理完成）
                    sleep 10
                    # 2. 发送 SIGTERM 给应用（应用自行优雅关闭）
                    kill -TERM 1
          # 注意：K8s 会同时发送 SIGTERM 和执行 preStop
          # preStop 完成后才会发送 SIGTERM
          # 如果 preStop 超时，会发送 SIGKILL 强制终止
```

**优雅关闭流程**：
1. K8s 决定终止 Pod
2. 同时执行：preStop hook + 发送 SIGTERM
3. 从 Endpoint 列表中移除 Pod（不再接收新请求）
4. 应用处理完已有请求后退出
5. 如果超过 terminationGracePeriodSeconds，发送 SIGKILL 强制终止

```yaml
# 更好的 preStop 配置（针对使用 Nginx Ingress 的场景）
lifecycle:
  preStop:
    exec:
      command:
        - /bin/sh
        - -c
        - |
          # 等待 Ingress Controller 更新 upstream 配置
          sleep 15
          # 等待已有请求处理完成
          while curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/health | grep -q 200; do
            sleep 1
          done
```

### 19.3 探针最佳实践

```yaml
# 三种探针类型：
# 1. livenessProbe  - 存活探针，失败则重启容器
# 2. readinessProbe - 就绪探针，失败则从 Service 摘除
# 3. startupProbe   - 启动探针，保护启动慢的应用

apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  template:
    spec:
      containers:
        - name: myapp
          image: myapp:v1
          ports:
            - containerPort: 8080

          # 启动探针：应用启动期间不检查其他探针
          # 适用于启动时间不确定的应用
          startupProbe:
            httpGet:
              path: /health
              port: 8080
            failureThreshold: 30       # 最多失败 30 次
            periodSeconds: 10          # 每 10 秒检查一次
            # 最长等待启动时间 = 30 * 10 = 300 秒

          # 存活探针：应用运行期间持续检查
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 0     # 有了 startupProbe 后可以为 0
            periodSeconds: 15          # 每 15 秒检查一次
            timeoutSeconds: 5          # 超时时间
            failureThreshold: 3        # 连续失败 3 次才重启
            # 注意：failureThreshold * periodSeconds 才是真正重启前的等待时间

          # 就绪探针：决定是否接收流量
          readinessProbe:
            httpGet:
              path: /ready
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
            timeoutSeconds: 3
            failureThreshold: 3        # 连续失败 3 次从 Service 摘除
            successThreshold: 1        # 成功 1 次就加入 Service

          resources:
            requests:
              cpu: "250m"
              memory: "256Mi"
            limits:
              cpu: "500m"
              memory: "512Mi"
```

**探针最佳实践总结**：
1. **使用 startupProbe**：保护启动慢的应用，避免 livenessProbe 在启动期间误杀
2. **livenessProbe 不要依赖外部服务**：如果数据库不可用就重启应用是不合理的
3. **readinessProbe 可以检查依赖**：确保所有依赖都就绪后才接收流量
4. **设置合理的 timeoutSeconds**：默认 1 秒通常太短
5. **HTTP 探针优于 TCP 探针**：HTTP 可以检查应用逻辑，TCP 只检查端口开放
6. **exec 探针开销较大**：每次检查都会 fork 进程，优先使用 HTTP/TCP 探针

---

## 20. 本地开发环境

```bash
# 使用 kind（Kubernetes in Docker）
# 安装
go install sigs.k8s.io/kind@latest
# 或下载二进制
curl -Lo ./kind https://kind.sigs.k8s.io/dl/v0.22.0/kind-linux-amd64
chmod +x ./kind && sudo mv ./kind /usr/local/bin/kind

# 创建集群
kind create cluster --name devops-learner

# 验证
kubectl cluster-info --context kind-devops-learner
kubectl get nodes

# 删除集群
kind delete cluster --name devops-learner
```

---

## 21. 动手实验

### Lab 1: 部署多服务应用

在 kind 上部署 Web + API + DB 的多服务应用，配置 Service 和 Ingress。

详见 [labs/01-multi-service.md](labs/01-multi-service.md)

### Lab 2: 配置 HPA 自动扩缩

为应用配置 HPA，使用压力测试验证自动扩容。

详见 [labs/02-hpa-lab.md](labs/02-hpa-lab.md)

### Lab 3: StatefulSet 部署有状态应用

部署 MySQL 主从复制，验证稳定网络标识和独立存储。

详见 [labs/03-statefulset-mysql.md](labs/03-statefulset-mysql.md)

### Lab 4: NetworkPolicy 网络隔离

配置 NetworkPolicy 实现 Namespace 间的网络隔离。

详见 [labs/04-network-policy.md](labs/04-network-policy.md)

### Cloud Lab: 连接 ACK 集群

连接阿里云 ACK 集群，部署应用并验证。

详见 [cloud-lab/ack-connect.md](cloud-lab/ack-connect.md)

---

## 下一步

- 自测清单 → [checkpoint.md](checkpoint.md)
- 下一模块 → [Module 09: 阿里云 ACK 实战](../09-k8s-alicloud-ack/)
