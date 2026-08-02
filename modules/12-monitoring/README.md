# Module 12: 监控体系

> 预计学习时间：4 天

## 目录

- [12.1 可观测性三大支柱](#121-可观测性三大支柱)
- [12.2 Prometheus 架构](#122-prometheus-架构)
- [12.3 PromQL 查询语言](#123-promql-查询语言)
- [12.4 Grafana Dashboard 设计](#124-grafana-dashboard-设计)
- [12.5 告警规则与 Alertmanager](#125-告警规则与-alertmanager)
- [12.6 SLI/SLO 概念与实践](#126-slislo-概念与实践)
- [12.7 阿里云集成](#127-阿里云集成)
- [实验](#实验)

---

## 12.1 可观测性三大支柱

### 什么是可观测性

**可观测性（Observability）** 是衡量系统内部状态的能力。传统监控是"我想知道 A，所以去监控 A"；
可观测性是"系统出了问题，我可以通过外部输出来推断内部发生了什么"。

### 三大支柱

```
┌──────────────────────────────────────────────────────┐
│                  可观测性三大支柱                       │
│                                                      │
│  ┌──────────┐  ┌──────────┐  ┌──────────────────┐  │
│  │ Metrics  │  │  Logs    │  │    Traces        │  │
│  │ (指标)   │  │ (日志)   │  │  (分布式追踪)     │  │
│  │          │  │          │  │                  │  │
│  │ CPU 80%  │  │ Error:   │  │ Request->A->B   │  │
│  │ 内存 2G  │  │ timeout  │  │ ->C (230ms)     │  │
│  │ 请求/s   │  │ at 14:30 │  │                  │  │
│  └──────────┘  └──────────┘  └──────────────────┘  │
│                                                      │
│  数值型，适合    离散事件，适合      请求链路，适合      │
│  聚合和告警     详细排查           微服务问题定位       │
└──────────────────────────────────────────────────────┘
```

#### Metrics（指标）

- **定义**：数值型时间序列数据，带时间戳
- **特点**：适合聚合、告警、趋势分析
- **示例**：CPU 使用率、请求 QPS、响应时间 P99
- **工具**：Prometheus、CloudMonitor

#### Logs（日志）

- **定义**：离散的事件记录
- **特点**：信息丰富，适合详细排查
- **示例**：错误堆栈、访问日志、审计日志
- **工具**：ELK Stack、阿里云 SLS

#### Traces（分布式追踪）

- **定义**：记录请求在分布式系统中的完整调用链路
- **特点**：可视化请求路径，定位性能瓶颈
- **示例**：一个 HTTP 请求经过了哪些服务，每个服务耗时多少
- **工具**：Jaeger、阿里云 ARMS

### 三者关系

```
用户报告"页面很慢"
    |
    +-- Metrics: 发现 API P99 从 200ms 飙升到 2000ms
    |
    +-- Traces: 发现慢请求都卡在 Service B -> Database 查询
    |
    +-- Logs: 发现数据库查询缺少索引，全表扫描
```

**最佳实践**：Metrics 发现问题 -> Traces 定位范围 -> Logs 找到根因

---

## 12.2 Prometheus 架构

### 什么是 Prometheus

**Prometheus** 是开源的监控和告警系统，由 SoundCloud 开发，现为 CNCF 毕业项目。
它是 Kubernetes 生态的事实标准监控系统。

### 架构概览

```
                    ┌─────────────────────────┐
                    │      Grafana            │
                    │   (可视化 Dashboard)     │
                    └──────────┬──────────────┘
                               │ 查询
                               v
┌──────────┐  scrape   ┌─────────────────────────┐
│  App A   │<──────────│      Prometheus         │
│ /metrics  │           │      Server             │
└──────────┘           │                         │
                       │  ┌───────────────────┐  │     ┌──────────────┐
┌──────────┐  scrape   │  │  TSDB (时序数据库) │  │     │ Alertmanager │
│  App B   │<──────────│  └───────────────────┘  │────>│              │
│ /metrics  │           │                         │     │ -> 钉钉通知  │
└──────────┘           └──────────┬──────────────┘     │ -> 邮件通知  │
                                  │                     │ -> Webhook   │
┌──────────┐  push    ┌──────────v──────────────┐     └──────────────┘
│  批处理   │────────>│     Pushgateway          │
│  Job     │          │  (短生命周期任务推送指标)  │
└──────────┘          └─────────────────────────┘
```

### 核心组件

| 组件 | 作用 |
|------|------|
| **Prometheus Server** | 拉取（scrape）和存储时间序列数据 |
| **Exporter** | 暴露各种系统的 metrics 端点 |
| **Pushgateway** | 接收短生命周期任务的推送指标 |
| **Alertmanager** | 处理告警（路由、分组、抑制、静默） |
| **Grafana** | 可视化和 Dashboard |

### 工作原理

1. **Pull（拉取）模式**：Prometheus 主动从目标的 `/metrics` 端点拉取数据
2. **时间序列数据**：每条数据由 metric name、labels、timestamp、value 组成
3. **存储**：本地 TSDB 存储，也可对接远程存储（Thanos、VictoriaMetrics）

### 常用 Exporter

| Exporter | 监控目标 | 默认端口 |
|----------|----------|----------|
| Node Exporter | Linux 服务器 | 9100 |
| cAdvisor | Docker 容器 | 8080 |
| MySQL Exporter | MySQL 数据库 | 9104 |
| Redis Exporter | Redis 缓存 | 9121 |
| Blackbox Exporter | 网络探针（HTTP/TCP） | 9115 |

### 安装 Prometheus

```bash
# 下载
wget https://github.com/prometheus/prometheus/releases/download/v2.47.0/prometheus-2.47.0.linux-amd64.tar.gz
tar xzf prometheus-2.47.0.linux-amd64.tar.gz
cd prometheus-2.47.0.linux-amd64

# 配置文件
cat > prometheus.yml << 'EOF'
global:
  scrape_interval: 15s
  evaluation_interval: 15s

alerting:
  alertmanagers:
    - static_configs:
        - targets:
          - localhost:9093

rule_files:
  - "alert_rules.yml"

scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'node'
    static_configs:
      - targets: ['localhost:9100']
EOF

# 启动
./prometheus --config.file=prometheus.yml
# 访问 http://localhost:9090
```

### 安装 Node Exporter

```bash
wget https://github.com/prometheus/node_exporter/releases/download/v1.6.1/node_exporter-1.6.1.linux-amd64.tar.gz
tar xzf node_exporter-1.6.1.linux-amd64.tar.gz
./node_exporter

# 验证
curl http://localhost:9100/metrics
```

### 在 Kubernetes 上部署

```bash
# 使用 kube-prometheus-stack（Helm 部署）
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm install kube-prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  --set grafana.adminPassword=admin123 \
  --set prometheus.prometheusSpec.retention=30d
```

---

## 12.3 PromQL 查询语言

### 什么是 PromQL

**PromQL（Prometheus Query Language）** 是 Prometheus 的查询语言，用于查询和操作时间序列数据。

### 基础查询

```promql
# 查询特定指标
node_cpu_seconds_total

# 按标签过滤
node_cpu_seconds_total{instance="192.168.1.10:9100"}

# 多标签过滤
node_cpu_seconds_total{instance="192.168.1.10:9100", mode="idle"}

# 正则匹配
node_cpu_seconds_total{instance=~"192.168.1.*"}

# 排除匹配
node_cpu_seconds_total{instance!~"192.168.1.10.*"}
```

### 数据模型

每条时间序列由 **metric name** + **labels** 唯一标识：

```
metric_name{label1="value1", label2="value2"} value timestamp

# 示例
node_cpu_seconds_total{cpu="0", instance="10.0.0.1:9100", job="node", mode="idle"} 12345.67
```

### 常用查询模式

#### CPU 使用率

```promql
# CPU 总使用率（百分比）
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# 各模式 CPU 使用率
rate(node_cpu_seconds_total[5m]) * 100
```

#### 内存使用

```promql
# 内存使用率
1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)

# 已用内存（GB）
(node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes) / 1024 / 1024 / 1024
```

#### 磁盘使用

```promql
# 磁盘使用率
1 - (node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"})

# 磁盘 IO 速率
rate(node_disk_read_bytes_total[5m])
rate(node_disk_written_bytes_total[5m])
```

#### 网络流量

```promql
# 网络接收速率（bytes/s）
rate(node_network_receive_bytes_total{device="eth0"}[5m])

# 网络发送速率（bytes/s）
rate(node_network_transmit_bytes_total{device="eth0"}[5m])
```

### 聚合函数

```promql
# sum - 求和
sum(rate(http_requests_total[5m])) by (job)

# avg - 平均值
avg(node_cpu_seconds_total{mode="idle"}) by (instance)

# max / min
max(rate(http_requests_total[5m])) by (handler)

# count - 计数
count(up == 1)  # 在线实例数量

# topk - 前 N 个
topk(5, rate(http_requests_total[5m]))

# histogram_quantile - 分位数
histogram_quantile(0.99, rate(http_request_duration_seconds_bucket[5m]))
```

### 时间函数

```promql
# rate() - 每秒平均增长率（最常用）
rate(http_requests_total[5m])

# irate() - 瞬时增长率
irate(http_requests_total[5m])

# increase() - 增量
increase(http_requests_total[1h])

# delta() - 差值（用于 gauge）
delta(node_memory_MemFree_bytes[5m])

# predict_linear() - 线性预测
predict_linear(node_filesystem_avail_bytes[1h], 4 * 3600)
# 预测 4 小时后的可用磁盘空间
```

### 常用告警查询

```promql
# 实例宕机
up == 0

# CPU 使用率 > 90%
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 90

# 内存使用率 > 90%
(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100 > 90

# 磁盘将在 4 小时内用完
predict_linear(node_filesystem_avail_bytes{mountpoint="/"}[1h], 4 * 3600) < 0
```

---

## 12.4 Grafana Dashboard 设计

### 什么是 Grafana

**Grafana** 是开源的可视化平台，支持多种数据源（Prometheus、Elasticsearch、MySQL 等），
用于创建交互式 Dashboard。

### 安装 Grafana

```bash
# Ubuntu
sudo add-apt-repository "deb https://packages.grafana.com/oss/deb stable main"
sudo apt-get update
sudo apt-get install -y grafana

sudo systemctl start grafana-server
sudo systemctl enable grafana-server
# 默认访问 http://localhost:3000
# 默认账号 admin/admin
```

### 核心概念

#### 数据源（Data Source）

```yaml
# 添加 Prometheus 数据源
# URL: http://localhost:9090
# Access: Server (default)
```

#### Panel（面板）

Panel 是 Dashboard 的基本单元，每个 Panel 展示一个查询结果。

**Panel 类型**：
- **Time series**：时间序列折线图（最常用）
- **Gauge**：仪表盘（当前值）
- **Stat**：大数字展示
- **Bar chart**：柱状图
- **Table**：表格
- **Heatmap**：热力图

#### Variable（变量）

Variable 让 Dashboard 可动态切换参数：

```
# 定义变量
# Name: instance
# Type: Query
# Data source: Prometheus
# Query: label_values(node_cpu_seconds_total, instance)

# 在 Panel 中使用
node_cpu_seconds_total{instance="$instance"}
```

#### Annotation（标注）

Annotation 在时间轴上标注事件（如部署、告警）。

### Dashboard 设计原则

1. **从全局到局部**：顶部展示全局概览，底部展示详细信息
2. **使用变量**：支持切换实例、时间范围
3. **合理颜色**：绿色=正常、黄色=警告、红色=错误
4. **单位正确**：CPU 用百分比、内存用 GB、网络用 Mbps

### 常用 Dashboard 模板

| Dashboard | ID | 用途 |
|-----------|-----|------|
| Node Exporter Full | 1860 | Linux 服务器监控 |
| Kubernetes Cluster | 7249 | K8s 集群监控 |
| MySQL Overview | 7366 | MySQL 监控 |
| Nginx Exporter | 9270 | Nginx 监控 |

**导入方式**：Grafana -> Import -> 输入 ID -> 选择数据源

---

## 12.5 告警规则与 Alertmanager

### 告警规则

```yaml
# alert_rules.yml
groups:
  - name: node_alerts
    rules:
      # 实例宕机
      - alert: InstanceDown
        expr: up == 0
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "实例 {{ $labels.instance }} 宕机"
          description: "{{ $labels.instance }} 已离线超过 1 分钟"

      # CPU 使用率过高
      - alert: HighCPUUsage
        expr: 100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 90
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "实例 {{ $labels.instance }} CPU 使用率过高"
          description: "CPU 使用率超过 90%，当前值: {{ $value | printf \"%.1f\" }}%"

      # 内存使用率过高
      - alert: HighMemoryUsage
        expr: (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100 > 90
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "实例 {{ $labels.instance }} 内存使用率过高"

      # 磁盘空间不足
      - alert: DiskSpaceLow
        expr: (1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100 > 85
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "实例 {{ $labels.instance }} 磁盘空间不足"

      # 磁盘即将用尽
      - alert: DiskSpaceCritical
        expr: predict_linear(node_filesystem_avail_bytes{mountpoint="/"}[1h], 4 * 3600) < 0
        for: 10m
        labels:
          severity: critical
        annotations:
          summary: "实例 {{ $labels.instance }} 磁盘即将用尽"
```

### Alertmanager 配置

```yaml
# alertmanager.yml
global:
  resolve_timeout: 5m

route:
  group_by: ['alertname', 'severity']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  receiver: 'default'

  routes:
    - match:
        severity: critical
      receiver: 'critical-alerts'
    - match:
        severity: warning
      receiver: 'warning-alerts'

receivers:
  - name: 'default'
    webhook_configs:
      - url: 'http://localhost:5001/webhook'

  - name: 'critical-alerts'
    webhook_configs:
      - url: 'http://localhost:5001/webhook'
        send_resolved: true

  - name: 'warning-alerts'
    webhook_configs:
      - url: 'http://localhost:5001/webhook'

# 抑制规则
inhibit_rules:
  - source_match:
      severity: 'critical'
    target_match:
      severity: 'warning'
    equal: ['alertname', 'instance']
```

### 钉钉 Webhook 告警

使用 prometheus-webhook-dingtalk 转发服务：

```bash
# 安装
wget https://github.com/timonwong/prometheus-webhook-dingtalk/releases/download/v2.1.0/prometheus-webhook-dingtalk-2.1.0.linux-amd64.tar.gz

# 配置
cat > config.yml << 'EOF'
targets:
  webhook:
    url: https://oapi.dingtalk.com/robot/send?access_token=YOUR_TOKEN
    mention:
      mobiles:
        - "13800138000"
EOF

# 启动
./prometheus-webhook-dingtalk --config.file=config.yml --web.listen-address=":5001"
```

### 告警状态

```
                  ┌─────────┐
                  │ Inactive │  <-- 条件不满足
                  └────┬─────┘
                       │ 条件满足
                       v
                  ┌─────────┐
                  │ Pending   │  <-- 等待 for 时间
                  └────┬─────┘
                       │ 超过 for 时间
                       v
                  ┌─────────┐
                  │ Firing    │  <-- 告警触发
                  └─────────┘
```

---

## 12.6 SLI/SLO 概念与实践

### 概念定义

- **SLI（Service Level Indicator，服务水平指标）**：衡量服务行为的定量度量
- **SLO（Service Level Objective，服务水平目标）**：SLI 的目标值或范围
- **SLA（Service Level Agreement，服务水平协议）**：与客户约定的 SLO，违约有惩罚

### 常见 SLI 示例

| 服务类型 | SLI | 典型 SLO |
|----------|-----|----------|
| API 服务 | 请求成功率 | >= 99.9% |
| API 服务 | 响应时间 P99 | <= 200ms |
| 数据处理 | 处理延迟 | <= 5 分钟 |
| 系统可用性 | 月度可用率 | >= 99.95% |

### PromQL 计算 SLI

```promql
# API 请求成功率
sum(rate(http_requests_total{status=~"2.."}[5m])) / sum(rate(http_requests_total[5m])) * 100

# 响应时间 P99
histogram_quantile(0.99, sum(rate(http_request_duration_seconds_bucket[5m])) by (le))

# 月度可用率
avg_over_time(up[30d]) * 100
```

### 错误预算（Error Budget）

```
SLO = 99.9%
错误预算 = 0.1% = 每月约 43 分钟

如果本月已用 30 分钟错误预算 -> 剩余 13 分钟
如果本月已用 50 分钟 -> 超出预算，需要冻结发布
```

```promql
# 计算错误预算消耗
(1 - (sum(rate(http_requests_total{status=~"2.."}[30d])) / sum(rate(http_requests_total[30d])))) / (1 - 0.999) * 100
```

---

## 12.7 阿里云集成

### CloudMonitor 基础监控

阿里云 CloudMonitor 提供开箱即用的监控能力：

- **ECS**：CPU、内存、磁盘、网络
- **RDS**：连接数、QPS、慢查询
- **SLB/ALB**：请求数、延迟、错误率
- **Redis**：命中率、内存使用、连接数

```bash
# 安装云监控插件
ARGUS_VERSION=3.5.9 /bin/bash -c "$(curl -sS https://cms-agent-cn-hangzhou.oss-cn-hangzhou-internal.aliyuncs.com/Argus/agent_install_China.sh)"
```

### ARMS Prometheus 托管版

阿里云 ARMS 提供托管的 Prometheus 服务，无需自建：

1. 进入 ACK 控制台 -> 集群 -> 运维管理 -> Prometheus 监控
2. 点击"启用 Prometheus 监控"
3. 自动部署 Prometheus + Grafana

### CloudMonitor 告警配置

```bash
# 使用阿里云 CLI 创建告警规则
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-CPU-High" \
  --Namespace acs_ecs_dashboard \
  --MetricName CPUUtilization \
  --Dimensions '[{"instanceId":"i-bp1xxxxxxxxxxxxx"}]' \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 90 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "your-contact-group" \
  --RegionId cn-hangzhou
```

---

## 实验

### Lab 1: 在 K8s 上部署 Prometheus + Grafana，配置告警

**目标**：在 ACK 集群上部署完整的监控系统

**步骤**：

1. **使用 Helm 部署 kube-prometheus-stack**

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
kubectl create namespace monitoring

helm install kube-prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --set grafana.adminPassword=admin123 \
  --set grafana.service.type=LoadBalancer \
  --set prometheus.prometheusSpec.retention=30d
```

2. **部署 prometheus-webhook-dingtalk**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: prometheus-webhook-dingtalk
  namespace: monitoring
spec:
  replicas: 1
  selector:
    matchLabels:
      app: webhook-dingtalk
  template:
    metadata:
      labels:
        app: webhook-dingtalk
    spec:
      containers:
        - name: webhook-dingtalk
          image: timonwong/prometheus-webhook-dingtalk:v2.1.0
          args:
            - --config.file=/etc/webhook/config.yml
            - --web.listen-address=:5001
          ports:
            - containerPort: 5001
          volumeMounts:
            - name: config
              mountPath: /etc/webhook
      volumes:
        - name: config
          configMap:
            name: dingtalk-config
```

3. **配置自定义告警规则**

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: custom-alerts
  namespace: monitoring
  labels:
    release: kube-prometheus
spec:
  groups:
    - name: kubernetes-apps
      rules:
        - alert: PodCrashLooping
          expr: rate(kube_pod_container_status_restarts_total[15m]) * 60 * 5 > 0
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "Pod {{ $labels.namespace }}/{{ $labels.pod }} 频繁重启"

        - alert: PodNotReady
          expr: kube_pod_status_ready{condition="true"} == 0
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "Pod {{ $labels.namespace }}/{{ $labels.pod }} 未就绪"
```

4. **验证部署**

```bash
kubectl get pods -n monitoring
kubectl get svc -n monitoring | grep grafana
kubectl port-forward -n monitoring svc/kube-prometheus-kube-prome-prometheus 9090:9090
```

详见 [labs/01-prometheus-grafana.md](labs/01-prometheus-grafana.md)

### Cloud-lab: 配置 CloudMonitor 告警 + 钉钉通知

**目标**：使用阿里云 CloudMonitor 配置告警规则，告警发送到钉钉

**步骤**：

1. **创建报警联系人组**

在 CloudMonitor 控制台 -> 报警服务 -> 报警联系人 -> 创建联系人组

2. **配置 ECS 告警规则**

```bash
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-CPU-Warning" \
  --Namespace acs_ecs_dashboard \
  --MetricName CPUUtilization \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 80 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou
```

3. **配置钉钉通知**

在 CloudMonitor 控制台 -> 报警服务 -> 报警通知 -> 创建报警回调：
- 回调类型：钉钉机器人
- Webhook URL：你的钉钉机器人 Webhook 地址

4. **测试告警**

```bash
# 在 ECS 上制造 CPU 负载
stress -c 4 --timeout 300
# 等待 5-10 分钟，检查钉钉是否收到告警
```

详见 [cloud-lab/cloudmonitor-alert.md](cloud-lab/cloudmonitor-alert.md)

---

## 总结

本模块学习了监控体系的核心概念和实践：

- **可观测性三大支柱**：Metrics、Logs、Traces
- **Prometheus**：Pull 模式、Exporter、时间序列数据
- **PromQL**：基础查询、聚合函数、常用查询模式
- **Grafana**：Dashboard 设计、数据源、Panel、Variable
- **告警**：Alertmanager 路由、抑制、钉钉通知
- **SLI/SLO**：服务水平指标与目标
- **阿里云集成**：CloudMonitor、ARMS Prometheus

完成本模块后，你应该能够：
- 部署 Prometheus + Grafana 监控系统
- 编写 PromQL 查询常用指标
- 配置告警规则并发送到钉钉
- 理解 SLI/SLO 并计算错误预算

---

## 下一步

- 自测清单 -> [checkpoint.md](checkpoint.md)
- 下一模块 -> [Module 13: 日志体系](../13-logging/)
