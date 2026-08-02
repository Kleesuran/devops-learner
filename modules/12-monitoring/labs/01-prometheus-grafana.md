# 实验：Prometheus + Grafana 监控

> 预计时间：75 分钟

## 实验目标

在本实验中，你将学习：

- 使用 Docker Compose 部署 Prometheus + Grafana + Node Exporter + Alertmanager
- 配置 Prometheus scrape targets，采集主机和容器指标
- 编写 PromQL 查询 CPU、内存、磁盘、网络等常用指标
- 在 Grafana 中创建 Dashboard，展示系统监控数据
- 配置告警规则并通过 Alertmanager 发送通知
- 理解 Prometheus 数据模型和 Pull 工作模式

---

## 前置条件

1. **一台 Linux 机器**（ECS 或本地虚拟机），至少 2GB 内存
2. **Docker** >= 20.10 和 **Docker Compose** >= 2.0 已安装
3. **网络**：能够访问 9090（Prometheus）、3000（Grafana）、9100（Node Exporter）端口

验证安装：

```bash
docker --version
docker compose version
```

---

## 详细步骤

### 步骤 1：创建项目目录

```bash
mkdir -p ~/monitoring-lab/{prometheus,grafana/provisioning/datasources,grafana/provisioning/dashboards,grafana/dashboards,alertmanager}
cd ~/monitoring-lab
```

目录结构：

```
monitoring-lab/
├── docker-compose.yml
├── prometheus/
│   ├── prometheus.yml          # Prometheus 主配置
│   └── alert_rules.yml         # 告警规则
├── alertmanager/
│   └── alertmanager.yml        # Alertmanager 配置
├── grafana/
│   ├── provisioning/
│   │   ├── datasources/
│   │   │   └── datasource.yml
│   │   └── dashboards/
│   │       └── dashboard.yml
│   └── dashboards/
│       └── node-overview.json  # 自定义 Dashboard
```

### 步骤 2：编写 Prometheus 配置

```yaml
# prometheus/prometheus.yml
global:
  scrape_interval: 15s        # 全局采集间隔
  evaluation_interval: 15s    # 规则评估间隔
  scrape_timeout: 10s         # 采集超时

# Alertmanager 配置
alerting:
  alertmanagers:
    - static_configs:
        - targets:
            - alertmanager:9093

# 告警规则文件
rule_files:
  - "alert_rules.yml"

# Scrape 配置
scrape_configs:
  # Prometheus 自身指标
  - job_name: "prometheus"
    static_configs:
      - targets: ["localhost:9090"]

  # Node Exporter（主机指标）
  - job_name: "node"
    static_configs:
      - targets: ["node-exporter:9100"]
        labels:
          instance: "host-machine"
          environment: "lab"

  # cAdvisor（Docker 容器指标）
  - job_name: "cadvisor"
    static_configs:
      - targets: ["cadvisor:8080"]
        labels:
          environment: "lab"
```

### 步骤 3：编写告警规则

```yaml
# prometheus/alert_rules.yml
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

      # CPU 使用率 > 80%
      - alert: HighCPUUsage
        expr: 100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 80
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "CPU 使用率过高"
          description: "实例 {{ $labels.instance }} CPU 使用率 {{ $value | printf \"%.1f\" }}%"

      # 内存使用率 > 85%
      - alert: HighMemoryUsage
        expr: (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100 > 85
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "内存使用率过高"
          description: "实例 {{ $labels.instance }} 内存使用率 {{ $value | printf \"%.1f\" }}%"

      # 磁盘使用率 > 80%
      - alert: DiskSpaceWarning
        expr: (1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100 > 80
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "磁盘空间不足"
          description: "根分区使用率 {{ $value | printf \"%.1f\" }}%"

      # 磁盘预测 4 小时内用尽
      - alert: DiskSpaceCritical
        expr: predict_linear(node_filesystem_avail_bytes{mountpoint="/"}[1h], 4 * 3600) < 0
        for: 10m
        labels:
          severity: critical
        annotations:
          summary: "磁盘即将用尽"
          description: "按当前速率，根分区将在 4 小时内用尽"

  - name: container_alerts
    rules:
      # 容器 CPU 使用率过高
      - alert: ContainerHighCPU
        expr: rate(container_cpu_usage_seconds_total{name!=""}[5m]) * 100 > 80
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "容器 {{ $labels.name }} CPU 使用率过高"
```

### 步骤 4：编写 Alertmanager 配置

```yaml
# alertmanager/alertmanager.yml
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
      receiver: 'critical'
    - match:
        severity: warning
      receiver: 'default'

receivers:
  - name: 'default'
    webhook_configs:
      - url: 'http://host.docker.internal:5001/webhook'
        send_resolved: true

  - name: 'critical'
    webhook_configs:
      - url: 'http://host.docker.internal:5001/webhook'
        send_resolved: true

# 抑制规则：critical 触发时抑制同一 alertname 的 warning
inhibit_rules:
  - source_match:
      severity: 'critical'
    target_match:
      severity: 'warning'
    equal: ['alertname', 'instance']
```

### 步骤 5：配置 Grafana 数据源和 Dashboard

```yaml
# grafana/provisioning/datasources/datasource.yml
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus:9090
    isDefault: true
    editable: true
```

```yaml
# grafana/provisioning/dashboards/dashboard.yml
apiVersion: 1

providers:
  - name: 'default'
    orgId: 1
    folder: ''
    type: file
    disableDeletion: false
    updateIntervalSeconds: 10
    options:
      path: /var/lib/grafana/dashboards
      foldersFromFilesStructure: false
```

### 步骤 6：编写 Docker Compose

```yaml
# docker-compose.yml
version: '3.8'

services:
  # Prometheus
  prometheus:
    image: prom/prometheus:v2.47.0
    container_name: prometheus
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus/prometheus.yml:/etc/prometheus/prometheus.yml
      - ./prometheus/alert_rules.yml:/etc/prometheus/alert_rules.yml
      - prometheus-data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--storage.tsdb.retention.time=15d'
      - '--web.console.libraries=/etc/prometheus/console_libraries'
      - '--web.console.templates=/etc/prometheus/consoles'
      - '--web.enable-lifecycle'      # 支持热重载配置
    restart: unless-stopped
    extra_hosts:
      - "host.docker.internal:host-gateway"

  # Node Exporter（主机指标采集）
  node-exporter:
    image: prom/node-exporter:v1.6.1
    container_name: node-exporter
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    command:
      - '--path.procfs=/host/proc'
      - '--path.rootfs=/rootfs'
      - '--path.sysfs=/host/sys'
      - '--collector.filesystem.mount-points-exclude=^/(sys|proc|dev|host|etc)($$|/)'
    restart: unless-stopped

  # cAdvisor（Docker 容器指标采集）
  cadvisor:
    image: gcr.io/cadvisor/cadvisor:v0.47.2
    container_name: cadvisor
    ports:
      - "8080:8080"
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
      - /dev/disk/:/dev/disk:ro
    privileged: true
    restart: unless-stopped

  # Alertmanager
  alertmanager:
    image: prom/alertmanager:v0.26.0
    container_name: alertmanager
    ports:
      - "9093:9093"
    volumes:
      - ./alertmanager/alertmanager.yml:/etc/alertmanager/alertmanager.yml
    command:
      - '--config.file=/etc/alertmanager/alertmanager.yml'
    restart: unless-stopped
    extra_hosts:
      - "host.docker.internal:host-gateway"

  # Grafana
  grafana:
    image: grafana/grafana:10.1.0
    container_name: grafana
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_USER=admin
      - GF_SECURITY_ADMIN_PASSWORD=admin123
      - GF_USERS_ALLOW_SIGN_UP=false
    volumes:
      - ./grafana/provisioning:/etc/grafana/provisioning
      - ./grafana/dashboards:/var/lib/grafana/dashboards
      - grafana-data:/var/lib/grafana
    restart: unless-stopped
    depends_on:
      - prometheus

volumes:
  prometheus-data:
  grafana-data:
```

### 步骤 7：启动所有服务

```bash
docker compose up -d

# 查看服务状态
docker compose ps

# 查看日志
docker compose logs -f prometheus
```

等待 30 秒后验证各服务：

```bash
# Prometheus
curl -s http://localhost:9090/-/healthy
# Prometheus Server is Healthy.

# Node Exporter
curl -s http://localhost:9100/metrics | head -5

# Alertmanager
curl -s http://localhost:9093/-/healthy
# OK

# Grafana
curl -s http://localhost:3000/api/health
# {"commit":"...","database":"ok","version":"10.1.0"}
```

### 步骤 8：在 Prometheus 中验证 Targets

打开浏览器访问 `http://<你的IP>:9090`：

1. 点击 **Status -> Targets**，确认所有 targets 状态为 **UP**
2. 点击 **Status -> Configuration**，确认配置已加载
3. 点击 **Status -> Rule Groups**，确认告警规则已加载

### 步骤 9：编写 PromQL 查询

在 Prometheus 的 Graph 页面（`http://<你的IP>:9090/graph`）练习以下查询：

```promql
# 1. CPU 总使用率（百分比）
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# 2. 内存使用率
(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100

# 3. 已用内存（GB）
(node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes) / 1024 / 1024 / 1024

# 4. 磁盘使用率
(1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100

# 5. 网络接收速率（MB/s）
rate(node_network_receive_bytes_total{device="eth0"}[5m]) / 1024 / 1024

# 6. 网络发送速率（MB/s）
rate(node_network_transmit_bytes_total{device="eth0"}[5m]) / 1024 / 1024

# 7. 在线 targets 数量
count(up == 1)

# 8. 磁盘 IO 读取速率
rate(node_disk_read_bytes_total[5m])

# 9. 系统负载
node_load1

# 10. 容器 CPU 使用率 Top 5
topk(5, rate(container_cpu_usage_seconds_total{name!=""}[5m]) * 100)
```

### 步骤 10：在 Grafana 中创建 Dashboard

1. 登录 Grafana：`http://<你的IP>:3000`（admin / admin123）
2. 点击 **+** -> **Dashboard** -> **Add a new panel**

**Panel 1：CPU 使用率（Gauge）**

- Title: CPU Usage
- Data source: Prometheus
- Query: `100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)`
- Panel type: Gauge
- Unit: Percent (0-100)
- Thresholds: 50 (yellow), 80 (red)

**Panel 2：内存使用率（Gauge）**

- Title: Memory Usage
- Query: `(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100`
- Panel type: Gauge
- Unit: Percent (0-100)

**Panel 3：磁盘使用率（Bar Gauge）**

- Title: Disk Usage
- Query: `(1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100`
- Panel type: Bar Gauge

**Panel 4：CPU 使用率趋势（Time Series）**

- Title: CPU Usage Over Time
- Query: `100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)`
- Panel type: Time series

**Panel 5：网络流量（Time Series）**

- Title: Network Traffic
- Query A (接收): `rate(node_network_receive_bytes_total{device="eth0"}[5m])`
- Query B (发送): `rate(node_network_transmit_bytes_total{device="eth0"}[5m])`
- Unit: bytes/sec

**Panel 6：在线实例（Stat）**

- Title: Targets Online
- Query: `count(up == 1)`
- Panel type: Stat

### 步骤 11：导入社区 Dashboard

在 Grafana 中导入预置的 Node Exporter Dashboard：

1. 点击 **Dashboards** -> **Import**
2. 输入 Dashboard ID: **1860**
3. 选择 Prometheus 数据源
4. 点击 **Import**

这个 Dashboard 包含了 CPU、内存、磁盘、网络等全面的监控面板。

### 步骤 12：测试告警

制造 CPU 负载触发告警：

```bash
# 在宿主机上制造 CPU 负载
stress -c 2 --timeout 120 &

# 或者在 Docker 容器中
docker exec -it node-exporter sh -c "dd if=/dev/zero of=/dev/null bs=1M count=100000 &"
```

等待 5-10 分钟后检查告警：

1. Prometheus -> **Alerts** 页面，查看 `HighCPUUsage` 是否变为 **FIRING**
2. Alertmanager -> 查看告警是否已路由到 receiver

停止负载：

```bash
kill %1  # 停止 stress 进程
```

### 步骤 13：热重载 Prometheus 配置

修改配置后无需重启容器：

```bash
# 修改 prometheus/prometheus.yml 后执行
curl -X POST http://localhost:9090/-/reload

# 验证配置已更新
curl -s http://localhost:9090/api/v1/status/config | python3 -m json.tool
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] 所有 5 个容器正常运行（`docker compose ps`）
- [ ] Prometheus Targets 页面所有 targets 状态为 UP
- [ ] 告警规则已加载，可以在 Alerts 页面看到
- [ ] PromQL 查询能返回正确的 CPU、内存、磁盘数据
- [ ] Grafana 可以登录，Prometheus 数据源已自动配置
- [ ] 自定义 Dashboard 至少包含 6 个 Panel
- [ ] 社区 Dashboard（ID 1860）导入成功
- [ ] CPU 负载测试后，告警规则变为 FIRING 状态
- [ ] 配置热重载功能正常

---

## 思考题

1. **Pull vs Push**：Prometheus 使用 Pull 模式采集数据。什么场景下 Pull 模式不合适？Pushgateway 解决了什么问题？

2. **rate() 函数**：为什么计算 CPU 使用率要用 `rate()` 而不是直接读取 `node_cpu_seconds_total` 的值？Counter 类型和 Gauge 类型的指标有什么区别？

3. **告警的 for 参数**：告警规则中的 `for: 5m` 是什么意思？如果不设置 `for`，告警行为会有什么变化？这样做的利弊是什么？

4. **数据保留**：`--storage.tsdb.retention.time=15d` 设置了 15 天数据保留。在生产环境中，如何设计长期存储方案？（提示：Thanos、VictoriaMetrics、远程存储）

5. **Dashboard 设计**：好的 Dashboard 应该遵循什么设计原则？如何避免"Dashboard 太多信息反而找不到重点"的问题？

---

## 清理步骤

```bash
# 1. 停止所有容器
cd ~/monitoring-lab
docker compose down

# 2. 停止并删除数据卷（完全清理）
docker compose down -v

# 3. 删除项目目录
cd ~
rm -rf ~/monitoring-lab

# 4. 清理 stress 进程（如果还在运行）
killall stress 2>/dev/null || true

# 5. 验证端口已释放
ss -tlnp | grep -E '9090|9093|9100|3000|8080'
```
