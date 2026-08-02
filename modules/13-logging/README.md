# Module 13: 日志体系

> 预计学习时间：4 天

## 目录

- [13.1 日志架构设计](#131-日志架构设计)
- [13.2 ELK Stack 基础](#132-elk-stack-基础)
- [13.3 日志结构化](#133-日志结构化)
- [13.4 日志采集方案](#134-日志采集方案)
- [13.5 日志查询与分析](#135-日志查询与分析)
- [13.6 阿里云 SLS 全面使用](#136-阿里云-sls-全面使用)
- [13.7 SLS vs ELK 对比](#137-sls-vs-elk-对比)
- [实验](#实验)

---

## 13.1 日志架构设计

### 日志的重要性

日志是系统排障的核心数据来源。当线上出现问题时，日志往往是第一个被检查的对象。
一个完善的日志系统可以帮助团队快速定位问题、分析趋势、满足合规要求。

### 日志架构全景

```
┌──────────────────────────────────────────────────────────────────┐
│                        日志架构全景                               │
│                                                                  │
│  ┌─────────┐  ┌─────────┐  ┌─────────┐                         │
│  │  App 1  │  │  App 2  │  │  App N  │   <-- 应用层            │
│  └────┬────┘  └────┬────┘  └────┬────┘                         │
│       │             │             │                              │
│       v             v             v                              │
│  ┌─────────┐  ┌─────────┐  ┌─────────┐                         │
│  │Filebeat │  │Filebeat │  │ Logtail │   <-- 采集层            │
│  └────┬────┘  └────┬────┘  └────┬────┘                         │
│       │             │             │                              │
│       v             v             v                              │
│  ┌──────────────────────────────────────┐                       │
│  │        Kafka / 直接传输               │   <-- 传输层          │
│  └──────────────────┬───────────────────┘                       │
│                     │                                            │
│                     v                                            │
│  ┌──────────────────────────────────────┐                       │
│  │  Elasticsearch / SLS / Loki          │   <-- 存储层          │
│  └──────────────────┬───────────────────┘                       │
│                     │                                            │
│                     v                                            │
│  ┌──────────────────────────────────────┐                       │
│  │  Kibana / Grafana / SLS Console      │   <-- 分析展示层      │
│  └──────────────────────────────────────┘                       │
│                     │                                            │
│                     v                                            │
│  ┌──────────────────────────────────────┐                       │
│  │  Alertmanager / SLS Alert             │   <-- 告警层          │
│  └──────────────────────────────────────┘                       │
└──────────────────────────────────────────────────────────────────┘
```

### 日志处理流程

1. **采集（Collection）**：从应用、系统收集日志
2. **传输（Transport）**：将日志发送到中央存储
3. **存储（Storage）**：持久化日志数据
4. **分析（Analysis）**：搜索、过滤、聚合日志
5. **告警（Alerting）**：基于日志模式触发告警
6. **归档（Archival）**：长期保存合规日志

### 日志分类

| 类型 | 示例 | 特点 |
|------|------|------|
| 应用日志 | 业务逻辑、错误堆栈 | 结构化，包含上下文 |
| 访问日志 | Nginx access.log | 请求级别，高频 |
| 系统日志 | syslog, journald | OS 级别事件 |
| 审计日志 | 操作记录、登录记录 | 安全合规 |
| 慢查询日志 | MySQL slow.log | 性能分析 |

---

## 13.2 ELK Stack 基础

### 什么是 ELK

**ELK Stack** 是最流行的开源日志管理平台：

- **Elasticsearch**：分布式搜索和分析引擎，存储和索引日志
- **Logstash**：数据处理管道，采集、转换、发送日志
- **Kibana**：可视化界面，搜索、分析、Dashboard

```
┌─────────┐     ┌──────────┐     ┌───────────────┐     ┌─────────┐
│ Filebeat │────>│ Logstash │────>│ Elasticsearch │────>│ Kibana  │
│ (采集)   │     │ (处理)    │     │ (存储/搜索)    │     │ (可视化) │
└─────────┘     └──────────┘     └───────────────┘     └─────────┘
```

现代架构中，Logstash 常被更轻量的 Filebeat 直接输出替代：

```
┌─────────┐     ┌───────────────┐     ┌─────────┐
│ Filebeat │────>│ Elasticsearch │────>│ Kibana  │
│          │     │               │     │         │
└─────────┘     └───────────────┘     └─────────┘
```

### Elasticsearch 核心概念

| 概念 | 说明 | 类比 |
|------|------|------|
| **Index（索引）** | 日志数据的逻辑容器 | 数据库 |
| **Document（文档）** | 一条日志记录（JSON） | 一行数据 |
| **Field（字段）** | 文档中的字段 | 列 |
| **Shard（分片）** | 索引的水平分割 | 数据分区 |
| **Replica（副本）** | 分片的备份 | 主从复制 |
| **Mapping（映射）** | 字段类型定义 | 表结构 |

### 安装 Elasticsearch

```bash
# 下载并解压
wget https://artifacts.elastic.co/downloads/elasticsearch/elasticsearch-8.10.4-linux-x86_64.tar.gz
tar xzf elasticsearch-8.10.4-linux-x86_64.tar.gz
cd elasticsearch-8.10.4

# 配置（开发环境单节点）
cat >> config/elasticsearch.yml << 'EOF'
cluster.name: devops-learner
node.name: node-1
network.host: 0.0.0.0
xpack.security.enabled: false
discovery.type: single-node
EOF

# 启动
./bin/elasticsearch -d

# 验证
curl http://localhost:9200
# {
#   "name" : "node-1",
#   "cluster_name" : "devops-learner",
#   "version" : { "number" : "8.10.4" },
#   "tagline" : "You Know, for Search"
# }
```

### 安装 Kibana

```bash
wget https://artifacts.elastic.co/downloads/kibana/kibana-8.10.4-linux-x86_64.tar.gz
tar xzf kibana-8.10.4-linux-x86_64.tar.gz
cd kibana-8.10.4

cat >> config/kibana.yml << 'EOF'
server.host: "0.0.0.0"
elasticsearch.hosts: ["http://localhost:9200"]
EOF

./bin/kibana &
# 访问 http://localhost:5601
```

### Filebeat 配置

```yaml
# filebeat.yml
filebeat.inputs:
  # Nginx 访问日志
  - type: log
    enabled: true
    paths:
      - /var/log/nginx/access.log
    fields:
      service: nginx
      log_type: access
    fields_under_root: true

  # 应用日志
  - type: log
    enabled: true
    paths:
      - /var/log/app/*.log
    fields:
      service: myapp
      log_type: app
    fields_under_root: true
    # 多行日志合并（Java 堆栈等）
    multiline:
      pattern: '^\d{4}-\d{2}-\d{2}|^{'
      negate: true
      match: after

# 输出到 Elasticsearch
output.elasticsearch:
  hosts: ["localhost:9200"]
  index: "logs-%{[service]}-%{+yyyy.MM.dd}"

setup.template:
  name: "logs"
  pattern: "logs-*"
```

### Logstash 配置

```ruby
# logstash.conf
input {
  beats {
    port => 5044
  }
}

filter {
  # 解析 Nginx 访问日志
  if [service] == "nginx" {
    grok {
      match => { "message" => "%{COMBINEDAPACHELOG}" }
    }
    date {
      match => [ "timestamp", "dd/MMM/yyyy:HH:mm:ss Z" ]
    }
    geoip {
      source => "clientip"
    }
  }

  # 解析应用 JSON 日志
  if [log_type] == "app" {
    json {
      source => "message"
    }
  }

  # 添加环境标签
  mutate {
    add_field => { "environment" => "production" }
  }
}

output {
  elasticsearch {
    hosts => ["localhost:9200"]
    index => "logs-%{[service]}-%{+YYYY.MM.dd}"
  }
}
```

---

## 13.3 日志结构化

### 为什么需要结构化日志

**非结构化日志**（难以搜索和分析）：
```
2024-01-15 10:30:45 INFO User login failed for user@example.com from 192.168.1.100
```

**结构化日志**（易于搜索、过滤、聚合）：
```json
{
  "timestamp": "2024-01-15T10:30:45.123Z",
  "level": "WARN",
  "service": "auth-service",
  "message": "User login failed",
  "user_email": "user@example.com",
  "client_ip": "192.168.1.100",
  "request_id": "req-abc-123",
  "trace_id": "trace-xyz-456"
}
```

### 日志级别

| 级别 | 含义 | 使用场景 |
|------|------|----------|
| **DEBUG** | 调试信息 | 开发环境，详细执行过程 |
| **INFO** | 一般信息 | 正常业务流程记录 |
| **WARN** | 警告 | 可能的问题，但不影响功能 |
| **ERROR** | 错误 | 功能异常，需要关注 |
| **FATAL** | 致命错误 | 系统无法继续运行 |

**最佳实践**：
- 生产环境至少 INFO 级别
- 避免在循环中打 DEBUG 日志
- ERROR 日志必须包含异常堆栈和上下文

### 结构化日志规范

```json
{
  "timestamp": "2024-01-15T10:30:45.123Z",
  "level": "ERROR",
  "message": "Database connection timeout",
  "service": "order-service",

  "request_id": "req-abc-123",
  "trace_id": "trace-xyz-456",
  "user_id": "u-789",
  "order_id": "ord-456",

  "environment": "production",
  "hostname": "order-service-7d8f9c",
  "version": "1.2.3",

  "error": {
    "type": "ConnectionTimeout",
    "message": "Connection to MySQL timed out after 30s",
    "stack_trace": "..."
  },

  "duration_ms": 30012,
  "db_host": "rm-bp1xxx.mysql.rds.aliyuncs.com"
}
```

### 各语言结构化日志示例

**Python（Flask）**：

```python
import logging
import json
from pythonjsonlogger import jsonlogger

# 配置 JSON 日志
logger = logging.getLogger()
logHandler = logging.StreamHandler()
formatter = jsonlogger.JsonFormatter(
    '%(timestamp)s %(level)s %(name)s %(message)s'
)
logHandler.setFormatter(formatter)
logger.addHandler(logHandler)
logger.setLevel(logging.INFO)

# 使用
@app.route('/order', methods=['POST'])
def create_order():
    request_id = str(uuid.uuid4())
    logger.info("Creating order", extra={
        "request_id": request_id,
        "user_id": current_user.id,
        "items_count": len(request.json['items'])
    })
```

**Java（Spring Boot）**：

```yaml
# application.yml
logging:
  pattern:
    console: >-
      {"timestamp":"%d{ISO8601}","level":"%level",
       "service":"${spring.application.name}",
       "message":"%msg","trace_id":"%X{traceId}"}%n
```

**Node.js**：

```javascript
const pino = require('pino');
const logger = pino({ level: 'info' });

logger.info({ request_id: req.id, user_id: user.id }, 'Processing request');
```

### Nginx 日志结构化

```nginx
# nginx.conf - JSON 格式访问日志
log_format json_combined escape=json
  '{'
    '"time_local":"$time_iso8601",'
    '"remote_addr":"$remote_addr",'
    '"request":"$request",'
    '"status":$status,'
    '"body_bytes_sent":$body_bytes_sent,'
    '"request_time":$request_time,'
    '"http_referrer":"$http_referer",'
    '"http_user_agent":"$http_user_agent",'
    '"upstream_response_time":"$upstream_response_time"'
  '}';

access_log /var/log/nginx/access.log json_combined;
```

---

## 13.4 日志采集方案

### Filebeat

**适用场景**：轻量级日志采集，直接发送到 Elasticsearch 或 Logstash

```yaml
# filebeat.yml
filebeat.inputs:
  - type: log
    paths:
      - /var/log/app/*.log
    # 多行日志合并（Java 堆栈）
    multiline:
      pattern: '^\d{4}-\d{2}-\d{2}|^{'
      negate: true
      match: after
    # 自定义字段
    fields:
      service: order-service
      environment: production
    fields_under_root: true
    # 排除调试日志
    exclude_lines: ['^DEBUG']

output.elasticsearch:
  hosts: ["localhost:9200"]
  index: "logs-order-service-%{+yyyy.MM.dd}"

logging.level: warning
```

### Fluentd

**适用场景**：需要复杂日志路由和转换

```xml
# fluent.conf
# 采集 Docker 容器日志
<source>
  @type tail
  path /var/log/containers/*.log
  pos_file /var/log/fluentd-containers.log.pos
  tag kubernetes.*
  read_from_head true
  <parse>
    @type json
    time_key time
    time_format %Y-%m-%dT%H:%M:%S.%NZ
  </parse>
</source>

# Kubernetes 元数据
<filter kubernetes.**>
  @type kubernetes_metadata
</filter>

# 输出到 Elasticsearch
<match kubernetes.**>
  @type elasticsearch
  host localhost
  port 9200
  logstash_format true
  logstash_prefix k8s
  <buffer>
    @type file
    path /var/log/fluentd-buffers/kubernetes
    flush_interval 5s
    retry_max_interval 30
    chunk_limit_size 2M
  </buffer>
</match>
```

### 阿里云 Logtail

**适用场景**：阿里云环境，与 SLS 深度集成

```bash
# 安装 Logtail
wget http://logtail-release-cn-hangzhou.oss-cn-hangzhou.aliyuncs.com/linux64/logtail.sh -O logtail.sh
chmod +x logtail.sh
./logtail.sh install cn-hangzhou
```

### Kubernetes 日志采集

在 K8s 中，日志采集有两种主要方式：

**方式 1：DaemonSet 采集节点日志**

```yaml
# filebeat-daemonset.yml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: filebeat
  namespace: kube-system
spec:
  selector:
    matchLabels:
      app: filebeat
  template:
    metadata:
      labels:
        app: filebeat
    spec:
      containers:
        - name: filebeat
          image: docker.elastic.co/beats/filebeat:8.10.4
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

**方式 2：Sidecar 采集容器日志**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  template:
    spec:
      containers:
        - name: app
          image: myapp:latest
          volumeMounts:
            - name: app-logs
              mountPath: /var/log/app

        - name: log-collector
          image: fluent/fluent-bit:latest
          volumeMounts:
            - name: app-logs
              mountPath: /var/log/app
              readOnly: true
            - name: fluent-bit-config
              mountPath: /fluent-bit/etc/

      volumes:
        - name: app-logs
          emptyDir: {}
        - name: fluent-bit-config
          configMap:
            name: fluent-bit-config
```

---

## 13.5 日志查询与分析

### Elasticsearch 查询

#### 基础查询

```json
// 全文搜索
GET /logs-*/_search
{
  "query": {
    "query_string": {
      "query": "error AND service:order-service"
    }
  }
}

// 字段匹配
GET /logs-*/_search
{
  "query": {
    "match": {
      "message": "connection timeout"
    }
  }
}

// 精确匹配
GET /logs-*/_search
{
  "query": {
    "term": {
      "level": "ERROR"
    }
  }
}
```

#### 组合查询

```json
// bool 查询
GET /logs-*/_search
{
  "query": {
    "bool": {
      "must": [
        { "match": { "level": "ERROR" } },
        { "range": { "timestamp": { "gte": "now-1h" } } }
      ],
      "must_not": [
        { "term": { "service": "debug-service" } }
      ],
      "should": [
        { "match": { "message": "timeout" } },
        { "match": { "message": "connection refused" } }
      ],
      "minimum_should_match": 1
    }
  }
}
```

#### 聚合分析

```json
// 按服务统计错误数量
GET /logs-*/_search
{
  "size": 0,
  "query": {
    "term": { "level.keyword": "ERROR" }
  },
  "aggs": {
    "services": {
      "terms": {
        "field": "service.keyword",
        "size": 20
      }
    }
  }
}

// 按时间统计错误趋势
GET /logs-*/_search
{
  "size": 0,
  "query": {
    "term": { "level.keyword": "ERROR" }
  },
  "aggs": {
    "errors_over_time": {
      "date_histogram": {
        "field": "timestamp",
        "fixed_interval": "5m"
      }
    }
  }
}
```

### Kibana 查询语法（KQL）

在 Kibana Discover 中使用 KQL（Kibana Query Language）：

```
# 全文搜索
error timeout

# 字段搜索
level:ERROR

# 组合查询
level:ERROR AND service:order-service

# 通配符
message:conn*

# 范围查询
status:[500 TO 599]

# 存在性查询
error:*

# 排除
NOT level:DEBUG
```

---

## 13.6 阿里云 SLS 全面使用

### 什么是 SLS

**阿里云日志服务（SLS，Simple Log Service）** 是阿里云提供的一站式日志管理平台，功能对标 ELK Stack 但无需自建。

### SLS 核心概念

| 概念 | 说明 |
|------|------|
| **Project** | 日志项目，资源隔离的顶层单元 |
| **Logstore** | 日志库，存储特定类型的日志 |
| **Logtail** | 日志采集 Agent |
| **索引（Index）** | 加速日志搜索 |
| **查询与分析** | 搜索日志 + SQL 分析 |
| **告警** | 基于查询结果触发告警 |
| **投递** | 将日志投递到 OSS/MaxCompute |

### SLS 架构

```
┌──────────┐  ┌──────────┐  ┌──────────┐
│   ECS    │  │   K8s    │  │  其他     │
│ (Logtail)│  │(Logtail) │  │ (API)    │
└────┬─────┘  └────┬─────┘  └────┬─────┘
     │              │              │
     v              v              v
┌─────────────────────────────────────────┐
│              SLS Project                │
│                                         │
│  ┌──────────┐  ┌──────────┐            │
│  │ Logstore │  │ Logstore │            │
│  │ (Nginx)  │  │ (App)    │            │
│  └──────────┘  └──────────┘            │
│                                         │
│  索引 | 查询 | 分析 | 告警 | 投递       │
└─────────────────────────────────────────┘
```

### 创建 Project 和 Logstore

```bash
# 创建 Project
aliyun sls CreateProject \
  --project devops-learner \
  --description "DevOps 学习项目日志" \
  --region cn-hangzhou

# 创建 Logstore
aliyun sls CreateLogStore \
  --project devops-learner \
  --logstore nginx-access \
  --ttl 30 \
  --shardCount 2 \
  --region cn-hangzhou

aliyun sls CreateLogStore \
  --project devops-learner \
  --logstore app-logs \
  --ttl 30 \
  --shardCount 2 \
  --region cn-hangzhou
```

### 配置索引

```bash
# 创建索引
aliyun sls CreateIndex \
  --project devops-learner \
  --logstore app-logs \
  --region cn-hangzhou \
  --body '{
    "keys": {
      "level": { "type": "text", "token": [",", " ", "\"", "'"] },
      "service": { "type": "text", "token": [",", " "] },
      "request_id": { "type": "text", "token": [",", " "] },
      "duration_ms": { "type": "long" },
      "status": { "type": "long" }
    },
    "line": {
      "caseSensitive": false,
      "chn": false,
      "token": [",", " ", "\"", "'"]
    }
  }'
```

### SLS 查询语法

SLS 支持两种查询模式：

**搜索语法**（类似 Elasticsearch）：

```
# 全文搜索
error timeout

# 字段搜索
level: ERROR

# 组合查询
level: ERROR AND service: order-service

# 通配符
message: conn*

# 范围查询
status >= 500 AND status < 600

# 模糊搜索
message ~ "timeout"

# 短语搜索
message: "connection timeout"
```

**分析语法**（SQL）：

```sql
-- 统计错误数量
* | SELECT count(*) as error_count WHERE level = 'ERROR'

-- 按服务统计错误
* | SELECT service, count(*) as cnt
  WHERE level = 'ERROR'
  GROUP BY service ORDER BY cnt DESC

-- 按时间统计错误趋势
* | SELECT date_format(__time__ - __time__ % 300, '%H:%i') as time,
    count(*) as cnt
  WHERE level = 'ERROR'
  GROUP BY time ORDER BY time

-- 计算 P99 响应时间
* | SELECT approx_percentile(duration_ms, 0.99) as p99

-- 统计 HTTP 状态码分布
* | SELECT status, count(*) as cnt
  GROUP BY status ORDER BY cnt DESC

-- 找出最慢的请求
* | SELECT request_id, duration_ms, message
  WHERE duration_ms > 1000
  ORDER BY duration_ms DESC LIMIT 20

-- 统计每分钟错误率
* | SELECT
    date_format(__time__ - __time__ % 60, '%H:%i') as minute,
    round(sum(CASE WHEN level = 'ERROR' THEN 1 ELSE 0 END)
      * 100.0 / count(*), 2) as error_rate
  GROUP BY minute ORDER BY minute
```

### SLS 告警配置

```bash
# 创建告警规则
aliyun sls CreateAlert \
  --project devops-learner \
  --body '{
    "name": "high-error-rate",
    "type": "sql",
    "logstore": "app-logs",
    "query": "* | SELECT round(sum(CASE WHEN level = '\''ERROR'\'' THEN 1 ELSE 0 END) * 100.0 / count(*), 2) as error_rate",
    "triggerCondition": "error_rate > 5",
    "severity": "high",
    "notificationList": [
      {
        "type": "dingtalk",
        "serviceUri": "https://oapi.dingtalk.com/robot/send?access_token=YOUR_TOKEN",
        "content": "错误率告警: 当前错误率 ${error_rate}%"
      }
    ],
    "checkFrequency": {
      "type": "FixedRate",
      "value": 1,
      "unit": "Minutes"
    }
  }'
```

### SLS 投递到 OSS（长期归档）

```bash
aliyun sls CreateOSSExport \
  --project devops-learner \
  --logstore app-logs \
  --region cn-hangzhou \
  --body '{
    "exportName": "app-logs-to-oss",
    "ossBucket": "log-archive-cn",
    "ossPrefix": "app-logs/{yyyy}/{MM}/{dd}/{HH}",
    "ossRoleArn": "acs:ram::123456789:role/sls-export-role",
    "contentType": "json",
    "compressionType": "snappy"
  }'
```

### 采集 ACK 集群日志

```yaml
# 使用 AliyunLogConfig CRD 自定义采集
apiVersion: log.alibabacloud.com/v1alpha1
kind: AliyunLogConfig
metadata:
  name: app-log-config
  namespace: default
spec:
  project: devops-learner
  logstore: app-logs
  logtailConfig:
    inputType: file
    configName: app-log
    inputDetail:
      logPath: /var/log/app
      filePattern: "*.log"
      logType: json_log
```

---

## 13.7 SLS vs ELK 对比

| 特性 | SLS | ELK |
|------|-----|-----|
| **部署方式** | 全托管服务 | 自建，需要运维 |
| **成本** | 按量付费 | 服务器成本 + 运维人力 |
| **扩展性** | 自动扩展 | 需要手动扩缩容 |
| **查询语言** | SQL + 搜索语法 | Lucene / KQL |
| **告警** | 内置，支持钉钉/短信/电话 | 需要额外配置 |
| **可视化** | 内置基础图表 | Kibana 功能丰富 |
| **生态集成** | 阿里云产品深度集成 | 开源生态广泛 |
| **数据安全** | 阿里云安全保障 | 自行管理 |
| **适用场景** | 阿里云用户、快速上手 | 多云/混合云、高度定制 |

**选择建议**：
- **选 SLS**：主要使用阿里云、想快速上手、不想运维日志系统
- **选 ELK**：多云/混合云环境、需要高度定制、有专业日志平台团队

---

## 实验

### Lab 1: 搭建 ELK 基础环境，编写日志查询

**目标**：在 ECS 上搭建 ELK，采集 Nginx 日志并查询分析

**步骤**：

1. **安装 Elasticsearch + Kibana**（参考 13.2 节）

2. **安装 Filebeat**

```bash
wget https://artifacts.elastic.co/downloads/beats/filebeat/filebeat-8.10.4-linux-x86_64.tar.gz
tar xzf filebeat-8.10.4-linux-x86_64.tar.gz
```

3. **配置 Filebeat 采集 Nginx 日志**

```yaml
# filebeat.yml
filebeat.inputs:
  - type: log
    paths:
      - /var/log/nginx/access.log
    fields:
      service: nginx
      log_type: access
    fields_under_root: true

output.elasticsearch:
  hosts: ["localhost:9200"]
  index: "logs-nginx-%{+yyyy.MM.dd}"
```

4. **启动 Filebeat**

```bash
./filebeat -e -c filebeat.yml
```

5. **在 Kibana 中查询**

```
# KQL 查询示例
service:nginx AND status:>=400
service:nginx AND request_time:>1
```

详见 [labs/01-elk-lab.md](labs/01-elk-lab.md)

### Cloud Lab: ACK 集群日志采集

**目标**：使用 SLS 采集 ACK 集群日志，编写分析查询，配置告警

**步骤**：

1. **创建 SLS Project**

```bash
aliyun sls CreateProject --project ack-logs-prod --region cn-hangzhou
```

2. **在 ACK 中启用日志组件**

在 ACK 控制台 -> 集群 -> 日志中心 -> 启用日志采集

3. **创建 AliyunLogConfig**

```yaml
apiVersion: log.alibabacloud.com/v1alpha1
kind: AliyunLogConfig
metadata:
  name: container-stdout
  namespace: kube-system
spec:
  project: ack-logs-prod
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
```

4. **编写分析查询**

```sql
-- 统计各命名空间的错误日志数量
* AND level:ERROR
| SELECT kubernetes_namespace, count(*) as error_count
  GROUP BY kubernetes_namespace ORDER BY error_count DESC

-- 找出最近 1 小时的异常 Pod
* AND level:ERROR
| SELECT kubernetes_pod_name, count(*) as cnt
  GROUP BY kubernetes_pod_name ORDER BY cnt DESC LIMIT 20
```

5. **配置告警**

在 SLS 控制台 -> 告警 -> 创建告警：
- 查询：`* AND level:ERROR | SELECT count(*) as error_count`
- 触发条件：`error_count > 100`
- 通知方式：钉钉 Webhook

详见 [cloud-lab/ack-logging.md](cloud-lab/ack-logging.md)

---

## 总结

本模块学习了日志体系的核心概念和实践：

- **日志架构**：采集 -> 传输 -> 存储 -> 分析 -> 告警
- **ELK Stack**：Elasticsearch + Logstash + Kibana
- **结构化日志**：JSON 格式、日志级别、上下文信息
- **采集方案**：Filebeat、Fluentd、Logtail
- **查询分析**：全文检索、字段分析、SQL 查询
- **阿里云 SLS**：Project、Logstore、索引、查询、告警、投递
- **SLS vs ELK**：各自适用场景

完成本模块后，你应该能够：
- 搭建 ELK 日志平台
- 编写结构化日志规范
- 使用 SLS 采集和分析日志
- 配置日志告警规则

---

## 下一步

- 自测清单 -> [checkpoint.md](checkpoint.md)
- 下一模块 -> [Module 14: 综合实战项目](../14-capstone/)
