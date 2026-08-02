# Cloud Lab：ACK 集群日志采集

> 预计时间：50 分钟

## 实验目标

在本实验中，你将学习：

- 配置阿里云 SLS（日志服务）采集 ACK 集群的所有 Pod 日志
- 使用 AliyunLogConfig CRD 自定义日志采集规则
- 在 SLS 中编写日志查询和分析语句（搜索语法 + SQL 分析）
- 配置基于日志的告警规则
- 创建日志分析 Dashboard
- 理解 ACK 集群日志采集的架构和最佳实践

---

## 前置条件

1. **ACK 集群**：已创建至少 2 个节点的托管版或专有版 ACK 集群
2. **SLS 服务**：已开通阿里云日志服务
3. **aliyun CLI**：已安装并配置 AccessKey，需要以下权限：
   - `AliyunLogFullAccess`
   - `AliyunCSManagedLogRole`（ACK 日志组件需要的角色）
4. **kubectl**：已配置 kubeconfig，可以访问 ACK 集群
5. **示例应用**：集群中运行了至少几个 Pod（用于产生日志）

验证环境：

```bash
# 验证集群连接
kubectl cluster-info
kubectl get nodes

# 验证 SLS
aliyun sls ListProject --region cn-hangzhou | head -20
```

---

## 详细步骤

### 步骤 1：创建 SLS Project

```bash
# 创建日志项目
PROJECT_NAME="ack-logs-$(date +%Y%m%d)"
aliyun sls CreateProject \
  --project ${PROJECT_NAME} \
  --description "ACK 集群日志采集" \
  --region cn-hangzhou

echo "SLS Project: ${PROJECT_NAME}"

# 创建 Logstore - 容器标准输出
aliyun sls CreateLogStore \
  --project ${PROJECT_NAME} \
  --logstore container-stdout \
  --ttl 30 \
  --shardCount 2 \
  --region cn-hangzhou

# 创建 Logstore - 应用文件日志
aliyun sls CreateLogStore \
  --project ${PROJECT_NAME} \
  --logstore app-file-logs \
  --ttl 30 \
  --shardCount 2 \
  --region cn-hangzhou

# 创建 Logstore - Ingress 日志
aliyun sls CreateLogStore \
  --project ${PROJECT_NAME} \
  --logstore ingress-logs \
  --ttl 30 \
  --shardCount 2 \
  --region cn-hangzhou

# 验证创建结果
aliyun sls ListLogStore \
  --project ${PROJECT_NAME} \
  --region cn-hangzhou
```

### 步骤 2：在 ACK 中启用日志组件

**方式 1：通过控制台启用**

1. 登录 [ACK 控制台](https://cs.console.aliyun.com/)
2. 选择集群 -> **运维管理** -> **组件管理**
3. 找到 **日志组件**（logtail-ds），点击安装
4. 选择关联的 SLS Project

**方式 2：通过 CLI 确认组件状态**

```bash
# 查看日志组件是否已安装
kubectl get ds -n kube-system | grep logtail

# ACK 会自动部署 logtail-ds DaemonSet 到每个节点
```

确认 Logtail DaemonSet 运行正常：

```bash
kubectl get pods -n kube-system | grep logtail

# 预期输出：
# logtail-ds-xxxxx   1/1   Running   0   1d
# logtail-ds-yyyyy   1/1   Running   0   1d
```

### 步骤 3：部署示例应用

部署一个产生各种 JSON 格式日志的示例应用：

```bash
cat << 'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: log-generator
  namespace: default
  labels:
    app: log-generator
    environment: lab
spec:
  replicas: 2
  selector:
    matchLabels:
      app: log-generator
  template:
    metadata:
      labels:
        app: log-generator
        environment: lab
    spec:
      containers:
      - name: generator
        image: python:3.11-slim
        command:
        - python3
        - -c
        - |
          import logging, json, time, random, os
          logging.basicConfig(level=logging.INFO)
          services = ['order-service', 'user-service', 'payment-service']
          levels = ['INFO', 'INFO', 'INFO', 'WARN', 'ERROR']
          messages = {
            'INFO': ['Request processed', 'Cache hit', 'Health check OK'],
            'WARN': ['Slow query detected', 'Cache miss rate high', 'Connection pool nearly full'],
            'ERROR': ['Database timeout', 'Connection refused', 'Out of memory']
          }
          counter = 0
          while True:
            level = random.choice(levels)
            service = random.choice(services)
            msg = random.choice(messages[level])
            log_entry = {
              'timestamp': time.strftime('%Y-%m-%dT%H:%M:%S'),
              'level': level,
              'service': service,
              'message': msg,
              'request_id': f'req-{counter:06d}',
              'hostname': os.uname().nodename,
              'duration_ms': random.randint(1, 5000) if level == 'ERROR' else random.randint(1, 500)
            }
            print(json.dumps(log_entry), flush=True)
            counter += 1
            time.sleep(random.uniform(0.5, 2.0))
---
apiVersion: v1
kind: Service
metadata:
  name: log-generator
  namespace: default
spec:
  selector:
    app: log-generator
  ports:
  - port: 80
    targetPort: 8080
EOF

# 验证 Pod 运行
kubectl get pods -l app=log-generator
kubectl logs -l app=log-generator --tail=5
```

### 步骤 4：配置容器标准输出采集

创建 AliyunLogConfig CRD，采集所有 Pod 的 stdout/stderr 日志：

```bash
cat << EOF | kubectl apply -f -
apiVersion: log.alibabacloud.com/v1alpha1
kind: AliyunLogConfig
metadata:
  name: container-stdout
  namespace: kube-system
spec:
  project: ${PROJECT_NAME}
  logstore: container-stdout
  logtailConfig:
    inputType: plugin
    configName: stdout-log
    inputDetail:
      plugin:
        inputs:
        - type: service_docker_stdout
          detail:
            Stdout: true
            Stderr: true
        processors:
        - type: processor_add_k8s_metadata
          detail:
            key: k8s_meta
EOF

# 验证 CRD 已创建
kubectl get aliyunlogconfig -n kube-system

# 等待 1-2 分钟让 Logtail 加载配置
sleep 120
```

### 步骤 5：为 Logstore 创建索引

```bash
# 为 container-stdout 创建索引
aliyun sls CreateIndex \
  --project ${PROJECT_NAME} \
  --logstore container-stdout \
  --region cn-hangzhou \
  --body '{
    "keys": {
      "level": { "type": "text", "token": [",", " ", "\"", "'"], "caseSensitive": false },
      "service": { "type": "text", "token": [",", " ", "\"", "'"], "caseSensitive": false },
      "message": { "type": "text", "token": [",", " ", "\"", "'"], "caseSensitive": false, "chn": true },
      "request_id": { "type": "text", "token": [",", " ", "\"", "'"], "caseSensitive": false },
      "hostname": { "type": "text", "token": [",", " ", "\"", "'"], "caseSensitive": false },
      "duration_ms": { "type": "long" },
      "kubernetes_namespace": { "type": "text", "token": [".", "_"] },
      "kubernetes_pod_name": { "type": "text", "token": [".", "_"] },
      "kubernetes_container_name": { "type": "text", "token": [".", "_"] },
      "kubernetes_labels_app": { "type": "text", "token": [".", "_"] }
    },
    "line": {
      "caseSensitive": false,
      "chn": true,
      "token": [",", " ", "\"", "'"]
    }
  }'

echo "索引创建成功"
```

### 步骤 6：验证日志采集

等待 2-3 分钟后，检查日志是否已采集到 SLS：

```bash
# 查询最近的日志
aliyun sls GetLogs \
  --project ${PROJECT_NAME} \
  --logstore container-stdout \
  --from $(date -d '10 minutes ago' +%s) \
  --to $(date +%s) \
  --query "*" \
  --line 5 \
  --region cn-hangzhou
```

在 SLS 控制台的查询页面使用以下查询验证：

```
# 查看所有日志
*

# 查看 ERROR 级别日志
level: ERROR

# 查看特定服务的日志
service: order-service

# 查看特定 Pod 的日志
kubernetes_pod_name: log-generator*
```

### 步骤 7：编写日志分析查询

在 SLS 控制台的查询/分析页面练习以下 SQL 分析语句：

**基础统计**：

```sql
-- 统计各服务的日志数量
* | SELECT service, count(*) as log_count
  GROUP BY service ORDER BY log_count DESC

-- 统计各日志级别的分布
* | SELECT level, count(*) as cnt
  GROUP BY level ORDER BY cnt DESC

-- 统计每分钟的日志量趋势
* | SELECT date_format(__time__ - __time__ % 60, '%H:%i') as minute,
    count(*) as log_count
  GROUP BY minute ORDER BY minute
```

**错误分析**：

```sql
-- 统计各服务的错误数量
level: ERROR | SELECT service, count(*) as error_count
  GROUP BY service ORDER BY error_count DESC

-- 统计每分钟错误率
* | SELECT
    date_format(__time__ - __time__ % 60, '%H:%i') as minute,
    count(*) as total,
    sum(CASE WHEN level = 'ERROR' THEN 1 ELSE 0 END) as errors,
    round(sum(CASE WHEN level = 'ERROR' THEN 1 ELSE 0 END) * 100.0 / count(*), 2) as error_rate
  GROUP BY minute ORDER BY minute
```

**性能分析**：

```sql
-- 计算平均响应时间
* | SELECT service, avg(duration_ms) as avg_duration,
    max(duration_ms) as max_duration,
    min(duration_ms) as min_duration
  GROUP BY service ORDER BY avg_duration DESC

-- 计算 P99 响应时间
* | SELECT service,
    approx_percentile(duration_ms, 0.99) as p99,
    approx_percentile(duration_ms, 0.95) as p95,
    approx_percentile(duration_ms, 0.50) as p50
  GROUP BY service

-- 找出最慢的请求（Top 10）
* | SELECT request_id, service, message, duration_ms
  ORDER BY duration_ms DESC LIMIT 10
```

**Pod 级别分析**：

```sql
-- 按 Pod 统计日志量
* | SELECT kubernetes_pod_name, count(*) as log_count
  GROUP BY kubernetes_pod_name ORDER BY log_count DESC

-- 按命名空间统计错误
level: ERROR | SELECT kubernetes_namespace, count(*) as error_count
  GROUP BY kubernetes_namespace ORDER BY error_count DESC

-- 找出最近 1 小时产生错误最多的 Pod
level: ERROR | SELECT kubernetes_pod_name, count(*) as cnt
  WHERE __time__ > now() - interval '1' hour
  GROUP BY kubernetes_pod_name ORDER BY cnt DESC LIMIT 20
```

### 步骤 8：配置日志告警

**告警 1：错误率过高**

在 SLS 控制台 -> 告警 -> 创建告警：

```bash
# 通过 CLI 创建告警（也可以使用控制台）
aliyun sls CreateAlert \
  --project ${PROJECT_NAME} \
  --region cn-hangzhou \
  --body '{
    "name": "high-error-rate",
    "type": "sql",
    "logstore": "container-stdout",
    "query": "* | SELECT round(sum(CASE WHEN level = '\''ERROR'\'' THEN 1 ELSE 0 END) * 100.0 / count(*), 2) as error_rate",
    "triggerCondition": "error_rate > 10",
    "severity": "high",
    "notificationList": [
      {
        "type": "dingtalk",
        "serviceUri": "https://oapi.dingtalk.com/robot/send?access_token=YOUR_TOKEN",
        "content": "错误率告警: 当前错误率 ${error_rate}%，超过阈值 10%"
      }
    ],
    "checkFrequency": {
      "type": "FixedRate",
      "value": 1,
      "unit": "Minutes"
    }
  }'
```

**告警 2：特定服务错误激增**

```bash
aliyun sls CreateAlert \
  --project ${PROJECT_NAME} \
  --region cn-hangzhou \
  --body '{
    "name": "service-error-spike",
    "type": "sql",
    "logstore": "container-stdout",
    "query": "level: ERROR | SELECT service, count(*) as error_count GROUP BY service",
    "triggerCondition": "error_count > 50",
    "severity": "medium",
    "notificationList": [
      {
        "type": "dingtalk",
        "serviceUri": "https://oapi.dingtalk.com/robot/send?access_token=YOUR_TOKEN",
        "content": "服务错误告警: ${service} 在最近 1 分钟内产生了 ${error_count} 条错误日志"
      }
    ],
    "checkFrequency": {
      "type": "FixedRate",
      "value": 1,
      "unit": "Minutes"
    }
  }'
```

**告警 3：慢请求检测**

```bash
aliyun sls CreateAlert \
  --project ${PROJECT_NAME} \
  --region cn-hangzhou \
  --body '{
    "name": "slow-requests",
    "type": "sql",
    "logstore": "container-stdout",
    "query": "* | SELECT service, count(*) as slow_count WHERE duration_ms > 3000 GROUP BY service",
    "triggerCondition": "slow_count > 5",
    "severity": "medium",
    "notificationList": [
      {
        "type": "dingtalk",
        "serviceUri": "https://oapi.dingtalk.com/robot/send?access_token=YOUR_TOKEN",
        "content": "慢请求告警: ${service} 有 ${slow_count} 个请求超过 3 秒"
      }
    ],
    "checkFrequency": {
      "type": "FixedRate",
      "value": 5,
      "unit": "Minutes"
    }
  }'
```

### 步骤 9：创建日志 Dashboard

在 SLS 控制台创建 Dashboard：

1. 进入 SLS 控制台 -> 选择 Project
2. 点击 **仪表盘** -> **新建仪表盘**
3. 名称：`ACK 集群日志分析`

添加以下图表：

**图表 1：日志量趋势**
- 查询：`* | SELECT date_format(__time__ - __time__ % 60, '%H:%i') as t, count(*) as cnt GROUP BY t ORDER BY t`
- 图表类型：折线图

**图表 2：日志级别分布**
- 查询：`* | SELECT level, count(*) as cnt GROUP BY level`
- 图表类型：饼图

**图表 3：各服务错误数**
- 查询：`level: ERROR | SELECT service, count(*) as cnt GROUP BY service ORDER BY cnt DESC`
- 图表类型：柱状图

**图表 4：错误率趋势**
- 查询：
```sql
* | SELECT
    date_format(__time__ - __time__ % 60, '%H:%i') as minute,
    round(sum(CASE WHEN level = 'ERROR' THEN 1 ELSE 0 END) * 100.0 / count(*), 2) as error_rate
  GROUP BY minute ORDER BY minute
```
- 图表类型：折线图

**图表 5：P99 响应时间**
- 查询：`* | SELECT approx_percentile(duration_ms, 0.99) as p99`
- 图表类型：统计图表（大数字）

**图表 6：Top 错误消息**
- 查询：`level: ERROR | SELECT message, count(*) as cnt GROUP BY message ORDER BY cnt DESC LIMIT 10`
- 图表类型：表格

### 步骤 10：配置日志投递到 OSS（长期归档）

```bash
# 创建归档 Bucket（如果还没有）
aliyun oss mb oss://${PROJECT_NAME}-archive --region cn-hangzhou

# 创建投递任务
aliyun sls CreateOSSExport \
  --project ${PROJECT_NAME} \
  --logstore container-stdout \
  --region cn-hangzhou \
  --body '{
    "exportName": "container-stdout-to-oss",
    "ossBucket": "'${PROJECT_NAME}'-archive",
    "ossPrefix": "logs/{yyyy}/{MM}/{dd}/{HH}",
    "ossRoleArn": "acs:ram::'$(aliyun configure get --profile default | grep access_key_id | awk "{print \$2}" | cut -d'"' -f2 | sed 's/.*://')':role/sls-export-role",
    "contentType": "json",
    "compressionType": "snappy"
  }'
```

> **注意**：投递到 OSS 需要创建 RAM Role 并授权 SLS 访问 OSS。具体步骤参考[阿里云文档](https://help.aliyun.com/document_detail/25971.html)。

### 步骤 11：采集特定应用的文件日志

如果应用将日志写入文件而非标准输出，使用以下配置：

```bash
cat << EOF | kubectl apply -f -
apiVersion: log.alibabacloud.com/v1alpha1
kind: AliyunLogConfig
metadata:
  name: app-file-log
  namespace: default
spec:
  project: ${PROJECT_NAME}
  logstore: app-file-logs
  logtailConfig:
    inputType: file
    configName: app-file-log
    inputDetail:
      logPath: /var/log/app
      filePattern: "*.log"
      logType: json_log
      topicFormat: /var/log/app/(\w+).log
      preserve: true
      preserveDepth: 1
      fileEncoding: utf8
      discardUnmatch: false
      maxDepth: 10
EOF
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] SLS Project 和 3 个 Logstore 已创建
- [ ] logtail-ds DaemonSet 在每个节点上运行
- [ ] 示例应用 Pod 正常运行并输出 JSON 日志
- [ ] AliyunLogConfig CRD 已创建
- [ ] 索引已配置，可以在 SLS 控制台搜索日志
- [ ] 日志查询能正确统计错误数量、服务分布、响应时间
- [ ] SQL 分析语句能返回正确的聚合结果
- [ ] 至少 3 条告警规则已创建
- [ ] Dashboard 已创建，包含 6 个图表
- [ ] OSS 投递任务已配置（可选）

---

## 思考题

1. **stdout vs 文件日志**：Kubernetes 中 Pod 日志输出到 stdout 和写入文件各有什么优缺点？为什么推荐容器日志输出到 stdout？

2. **AliyunLogConfig CRD**：AliyunLogConfig 是如何工作的？Logtail 如何发现并加载新的 CRD 配置？与手动在 SLS 控制台配置有什么区别？

3. **索引设计**：为什么需要为日志创建索引？索引对查询性能和存储成本有什么影响？哪些字段应该建索引，哪些不需要？

4. **告警设计**：日志告警和指标告警（如 Prometheus 告警）有什么区别？什么场景适合用日志告警？如何避免日志告警的"噪音"问题？

5. **成本控制**：SLS 按数据量收费。如果集群日志量非常大（每天 100GB+），如何优化日志采集成本？（提示：过滤、采样、分级存储）

---

## 清理步骤

```bash
# 1. 删除 AliyunLogConfig CRD
kubectl delete aliyunlogconfig container-stdout -n kube-system
kubectl delete aliyunlogconfig app-file-log -n default 2>/dev/null || true

# 2. 删除示例应用
kubectl delete deployment log-generator -n default
kubectl delete service log-generator -n default

# 3. 删除 SLS 告警规则（在控制台操作或使用 CLI）
# 登录 SLS 控制台 -> 告警 -> 删除所有告警规则

# 4. 删除 SLS Project（会同时删除所有 Logstore 和数据）
aliyun sls DeleteProject \
  --project ${PROJECT_NAME} \
  --region cn-hangzhou

# 5. 删除 OSS 归档数据（如果创建了）
aliyun oss rm oss://${PROJECT_NAME}-archive --recursive --force
aliyun oss rm oss://${PROJECT_NAME}-archive -b

# 6. 在 SLS 控制台确认清理完成
aliyun sls ListProject --region cn-hangzhou
# 应该不再包含 ack-logs-* 项目
```
