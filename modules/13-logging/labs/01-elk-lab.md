# 实验：ELK Stack 日志系统

> 预计时间：75 分钟

## 实验目标

在本实验中，你将学习：

- 使用 Docker Compose 部署 Elasticsearch + Logstash + Kibana
- 配置 Logstash Pipeline，实现日志的采集、过滤和转换
- 使用 Grok 过滤器解析非结构化日志
- 将示例日志数据导入 Elasticsearch
- 在 Kibana 中创建 Index Pattern、可视化和 Dashboard
- 理解 ELK Stack 各组件的角色和数据流向

---

## 前置条件

1. **一台 Linux 机器**，至少 4GB 内存（Elasticsearch 比较吃内存）
2. **Docker** >= 20.10 和 **Docker Compose** >= 2.0 已安装
3. **系统配置**：需要调整 vm.max_map_count

```bash
# 必须配置，否则 Elasticsearch 无法启动
sudo sysctl -w vm.max_map_count=262144
echo "vm.max_map_count=262144" | sudo tee -a /etc/sysctl.conf

# 验证
docker --version
docker compose version
sysctl vm.max_map_count
```

---

## 详细步骤

### 步骤 1：创建项目目录

```bash
mkdir -p ~/elk-lab/{elasticsearch,logstash/{pipeline,config},kibana,sample-logs}
cd ~/elk-lab
```

目录结构：

```
elk-lab/
├── docker-compose.yml
├── elasticsearch/
│   └── elasticsearch.yml
├── logstash/
│   ├── config/
│   │   └── logstash.yml
│   └── pipeline/
│       └── main.conf
├── kibana/
│   └── kibana.yml
└── sample-logs/
    ├── nginx-access.log
    ├── app-json.log
    └── syslog.log
```

### 步骤 2：编写 Elasticsearch 配置

```yaml
# elasticsearch/elasticsearch.yml
cluster.name: elk-lab
node.name: elk-node-1
network.host: 0.0.0.0
discovery.type: single-node

# 关闭安全功能（实验环境）
xpack.security.enabled: false
xpack.security.enrollment.enabled: false

# 性能调优（适合 4GB 内存的机器）
# 实际生产环境应根据数据量调整
```

### 步骤 3：编写 Kibana 配置

```yaml
# kibana/kibana.yml
server.name: elk-lab-kibana
server.host: "0.0.0.0"
elasticsearch.hosts: ["http://elasticsearch:9200"]

# 关闭安全功能
xpack.security.enabled: false
xpack.encryptedSavedObjects.encryptionKey: "at-least-32-chars-long-for-kibana-encryption"
```

### 步骤 4：编写 Logstash 配置

```yaml
# logstash/config/logstash.yml
http.host: "0.0.0.0"
xpack.monitoring.enabled: false
path.config: /usr/share/logstash/pipeline
```

```ruby
# logstash/pipeline/main.conf
input {
  # 从文件读取 Nginx 访问日志
  file {
    path => "/var/log/sample/nginx-access.log"
    start_position => "beginning"
    sincedb_path => "/dev/null"
    tags => ["nginx"]
  }

  # 从文件读取应用 JSON 日志
  file {
    path => "/var/log/sample/app-json.log"
    start_position => "beginning"
    sincedb_path => "/dev/null"
    codec => "json"
    tags => ["app"]
  }

  # 从文件读取系统日志
  file {
    path => "/var/log/sample/syslog.log"
    start_position => "beginning"
    sincedb_path => "/dev/null"
    tags => ["syslog"]
  }
}

filter {
  # 解析 Nginx 访问日志
  if "nginx" in [tags] {
    grok {
      match => {
        "message" => "%{IPORHOST:client_ip} - %{USER:ident} \[%{HTTPDATE:timestamp}\] \"%{WORD:method} %{URIPATHPARAM:request} HTTP/%{NUMBER:http_version}\" %{NUMBER:status} %{NUMBER:bytes} \"%{URI:referer}\" \"%{DATA:user_agent}\" %{NUMBER:response_time}"
      }
    }
    date {
      match => ["timestamp", "dd/MMM/yyyy:HH:mm:ss Z"]
      target => "@timestamp"
    }
    mutate {
      remove_field => ["timestamp", "ident"]
      convert => {
        "status" => "integer"
        "bytes" => "integer"
        "response_time" => "float"
      }
    }
    # 标记慢请求
    if [response_time] > 1.0 {
      mutate {
        add_tag => ["slow_request"]
      }
    }
    # 根据状态码标记错误
    if [status] >= 400 {
      mutate {
        add_field => { "error_type" => "http_error" }
      }
    }
  }

  # 处理应用 JSON 日志
  if "app" in [tags] {
    # JSON codec 已自动解析，这里做额外处理
    if [duration_ms] {
      mutate {
        convert => { "duration_ms" => "integer" }
      }
    }
    # 标记错误日志
    if [level] == "ERROR" or [level] == "FATAL" {
      mutate {
        add_tag => ["error"]
      }
    }
  }

  # 解析系统日志
  if "syslog" in [tags] {
    grok {
      match => {
        "message" => "%{SYSLOGTIMESTAMP:syslog_timestamp} %{HOSTNAME:hostname} %{PROG:program}(?:\[%{POSINT:pid}\])?: %{GREEDYDATA:syslog_message}"
      }
    }
    date {
      match => ["syslog_timestamp", "MMM  d HH:mm:ss", "MMM dd HH:mm:ss"]
      target => "@timestamp"
    }
    mutate {
      remove_field => ["syslog_timestamp"]
    }
  }

  # 所有日志添加公共字段
  mutate {
    add_field => {
      "environment" => "lab"
      "datacenter" => "cn-hangzhou"
    }
  }
}

output {
  elasticsearch {
    hosts => ["elasticsearch:9200"]
    index => "logs-%{[tags][0]}-%{+YYYY.MM.dd}"
  }
  # 调试输出（生产环境可注释掉）
  stdout {
    codec => rubydebug
  }
}
```

### 步骤 5：准备示例日志数据

```bash
# Nginx 访问日志（Common Log Format + response_time）
cat > sample-logs/nginx-access.log << 'LOGEOF'
192.168.1.100 - - [15/Jan/2024:10:30:45 +0800] "GET /api/users HTTP/1.1" 200 1234 "-" "Mozilla/5.0" 0.045
192.168.1.101 - - [15/Jan/2024:10:30:46 +0800] "POST /api/orders HTTP/1.1" 201 567 "-" "curl/7.68.0" 0.123
192.168.1.102 - - [15/Jan/2024:10:30:47 +0800] "GET /api/products HTTP/1.1" 200 8901 "https://example.com" "Mozilla/5.0" 0.032
10.0.0.50 - - [15/Jan/2024:10:30:48 +0800] "GET /api/users/999 HTTP/1.1" 404 89 "-" "Python-urllib/3.9" 0.008
192.168.1.100 - - [15/Jan/2024:10:30:49 +0800] "POST /api/checkout HTTP/1.1" 500 234 "-" "Mozilla/5.0" 2.345
192.168.1.103 - - [15/Jan/2024:10:30:50 +0800] "GET /static/style.css HTTP/1.1" 200 4567 "https://example.com/index.html" "Mozilla/5.0" 0.003
10.0.0.51 - - [15/Jan/2024:10:30:51 +0800] "DELETE /api/users/1 HTTP/1.1" 403 123 "-" "PostmanRuntime/7.32" 0.015
192.168.1.104 - - [15/Jan/2024:10:30:52 +0800] "GET /api/health HTTP/1.1" 200 45 "-" "kube-probe/1.28" 0.001
192.168.1.100 - - [15/Jan/2024:10:30:53 +0800] "PUT /api/users/5 HTTP/1.1" 200 678 "-" "Mozilla/5.0" 1.567
192.168.1.105 - - [15/Jan/2024:10:30:54 +0800] "GET /api/reports HTTP/1.1" 502 0 "-" "Mozilla/5.0" 30.001
LOGEOF

# 应用 JSON 日志
cat > sample-logs/app-json.log << 'LOGEOF'
{"timestamp":"2024-01-15T10:30:45.100+08:00","level":"INFO","service":"order-service","message":"Order created successfully","request_id":"req-001","user_id":"u-100","order_id":"ord-501","duration_ms":120}
{"timestamp":"2024-01-15T10:30:46.200+08:00","level":"INFO","service":"order-service","message":"Payment processed","request_id":"req-002","user_id":"u-101","order_id":"ord-502","duration_ms":350}
{"timestamp":"2024-01-15T10:30:47.300+08:00","level":"WARN","service":"order-service","message":"Slow database query detected","request_id":"req-003","query":"SELECT * FROM orders WHERE status='pending'","duration_ms":2500}
{"timestamp":"2024-01-15T10:30:48.400+08:00","level":"ERROR","service":"order-service","message":"Database connection timeout","request_id":"req-004","error":"ConnectionTimeout","duration_ms":30000,"db_host":"rm-bp1xxx.mysql.rds.aliyuncs.com"}
{"timestamp":"2024-01-15T10:30:49.500+08:00","level":"INFO","service":"user-service","message":"User login successful","request_id":"req-005","user_id":"u-102","ip":"192.168.1.100","duration_ms":45}
{"timestamp":"2024-01-15T10:30:50.600+08:00","level":"ERROR","service":"payment-service","message":"Payment gateway unreachable","request_id":"req-006","error":"ConnectionRefused","gateway":"https://pay.example.com","duration_ms":5000}
{"timestamp":"2024-01-15T10:30:51.700+08:00","level":"INFO","service":"order-service","message":"Order shipped","request_id":"req-007","order_id":"ord-500","tracking":"SF1234567890","duration_ms":80}
{"timestamp":"2024-01-15T10:30:52.800+08:00","level":"FATAL","service":"order-service","message":"Out of memory error","request_id":"req-008","heap_used":"3.8GB","heap_max":"4GB","duration_ms":0}
LOGEOF

# 系统日志
cat > sample-logs/syslog.log << 'LOGEOF'
Jan 15 10:30:45 web-server-01 systemd[1]: Started Session 1234 of user root.
Jan 15 10:30:46 web-server-01 kernel: [UFW BLOCK] IN=eth0 OUT= SRC=10.0.0.99 DST=192.168.1.10 PROTO=TCP DPT=22
Jan 15 10:30:47 web-server-01 sshd[5678]: Accepted publickey for root from 192.168.1.100 port 54321
Jan 15 10:30:48 db-server-01 mysqld[1234]: Slow query: SELECT * FROM users WHERE email='test@example.com' (3.2s)
Jan 15 10:30:49 web-server-01 nginx[2345]: upstream timed out (110: Connection timed out) while connecting to upstream
Jan 15 10:30:50 db-server-01 kernel: Out of memory: Kill process 3456 (java) score 900 or sacrifice child
Jan 15 10:30:51 web-server-01 cron[3456]: (root) CMD (/usr/local/bin/backup.sh)
Jan 15 10:30:52 web-server-01 systemd[1]: docker.service: Main process exited, code=exited, status=1/FAILURE
LOGEOF
```

### 步骤 6：编写 Docker Compose

```yaml
# docker-compose.yml
version: '3.8'

services:
  elasticsearch:
    image: docker.elastic.co/elasticsearch/elasticsearch:8.10.4
    container_name: elasticsearch
    environment:
      - discovery.type=single-node
      - xpack.security.enabled=false
      - ES_JAVA_OPTS=-Xms512m -Xmx512m
    ports:
      - "9200:9200"
    volumes:
      - ./elasticsearch/elasticsearch.yml:/usr/share/elasticsearch/config/elasticsearch.yml
      - es-data:/usr/share/elasticsearch/data
    healthcheck:
      test: ["CMD-SHELL", "curl -s http://localhost:9200/_cluster/health | grep -q '\"status\":\"green\"\\|\"status\":\"yellow\"'"]
      interval: 10s
      timeout: 5s
      retries: 10
    restart: unless-stopped

  logstash:
    image: docker.elastic.co/logstash/logstash:8.10.4
    container_name: logstash
    ports:
      - "5044:5044"
      - "9600:9600"
    volumes:
      - ./logstash/config/logstash.yml:/usr/share/logstash/config/logstash.yml
      - ./logstash/pipeline:/usr/share/logstash/pipeline
      - ./sample-logs:/var/log/sample:ro
    environment:
      - LS_JAVA_OPTS=-Xms256m -Xmx256m
    depends_on:
      elasticsearch:
        condition: service_healthy
    restart: unless-stopped

  kibana:
    image: docker.elastic.co/kibana/kibana:8.10.4
    container_name: kibana
    ports:
      - "5601:5601"
    volumes:
      - ./kibana/kibana.yml:/usr/share/kibana/config/kibana.yml
    environment:
      - xpack.security.enabled=false
      - xpack.encryptedSavedObjects.encryptionKey=at-least-32-chars-long-for-kibana-encryption
    depends_on:
      elasticsearch:
        condition: service_healthy
    restart: unless-stopped

volumes:
  es-data:
```

### 步骤 7：启动 ELK Stack

```bash
docker compose up -d

# 等待服务启动（Elasticsearch 需要 30-60 秒）
echo "等待 Elasticsearch 启动..."
until curl -s http://localhost:9200/_cluster/health | grep -q '"status":"green"\|"status":"yellow"'; do
  sleep 3
  echo -n "."
done
echo " Elasticsearch 已就绪！"

# 查看所有容器状态
docker compose ps

# 查看 Logstash 日志确认 Pipeline 加载
docker compose logs logstash | tail -20
```

### 步骤 8：验证数据已导入

```bash
# 等待 Logstash 处理完所有日志（约 30 秒）
sleep 30

# 查看所有索引
curl -s http://localhost:9200/_cat/indices?v

# 预期看到类似：
# health status index                    uuid  docs.count
# green  open   logs-nginx-2024.01.15    ...   10
# green  open   logs-app-2024.01.15      ...   8
# green  open   logs-syslog-2024.01.15   ...   8

# 查看 Nginx 日志样本
curl -s 'http://localhost:9200/logs-nginx-*/_search?pretty&size=2'

# 查看应用日志样本
curl -s 'http://localhost:9200/logs-app-*/_search?pretty&size=2'

# 搜索错误日志
curl -s 'http://localhost:9200/logs-*/_search?pretty' -H 'Content-Type: application/json' -d '{
  "query": {
    "bool": {
      "must": [
        { "match": { "level": "ERROR" } }
      ]
    }
  }
}'
```

### 步骤 9：在 Kibana 中创建 Index Pattern

1. 打开 Kibana：`http://<你的IP>:5601`
2. 进入 **Management** -> **Stack Management** -> **Data Views**（旧版叫 Index Patterns）
3. 点击 **Create data view**：
   - Name: `logs-*`
   - Index pattern: `logs-*`
   - Timestamp field: `@timestamp`
4. 点击 **Save data view**

### 步骤 10：在 Kibana Discover 中探索日志

进入 **Analytics** -> **Discover**：

1. 选择 Data View: `logs-*`
2. 在搜索栏中练习 KQL 查询：

```
# 查看所有日志
*

# 只看 Nginx 日志
tags: nginx

# 只看错误日志
level: ERROR

# 查看 HTTP 5xx 错误
tags: nginx AND status: >= 500

# 查看慢请求
tags: slow_request

# 查看特定服务
service: order-service

# 组合查询
tags: app AND level: ERROR AND service: order-service
```

3. 在左侧字段列表中，点击感兴趣的字段（如 `status`、`level`、`service`）查看分布

### 步骤 11：创建 Kibana 可视化

进入 **Analytics** -> **Visualize Library** -> **Create visualization**：

**可视化 1：HTTP 状态码分布（Pie Chart）**

- 类型：Pie
- 指标：Count
- 分组：Terms aggregation on `status` field
- 排序：Count descending, Size 10

**可视化 2：日志级别分布（Donut Chart）**

- 类型： Donut
- 指标：Count
- 分组：Terms aggregation on `level` field

**可视化 3：请求响应时间趋势（Line Chart）**

- 类型：Line
- Y 轴：Average of `response_time`
- X 轴：Date Histogram on `@timestamp`, interval: auto

**可视化 4：各服务错误数量（Bar Chart）**

- 类型：Vertical Bar
- 指标：Count
- 过滤：`level: ERROR OR level: FATAL`
- X 轴：Terms aggregation on `service` field

**可视化 5：慢请求统计（Metric）**

- 类型：Metric
- 指标：Count
- 过滤：`tags: slow_request`

### 步骤 12：创建 Dashboard

1. 进入 **Analytics** -> **Dashboard** -> **Create dashboard**
2. 名称：`日志分析总览`
3. 点击 **Add from library**，添加刚才创建的 5 个可视化
4. 调整布局：
   - 第一行：HTTP 状态码分布（左）+ 日志级别分布（右）
   - 第二行：请求响应时间趋势（全宽）
   - 第三行：各服务错误数量（左）+ 慢请求统计（右）
5. 点击 **Save** 保存 Dashboard

### 步骤 13：使用 Kibana 聚合查询

在 **Dev Tools** 中练习 Elasticsearch 查询：

```json
// 按服务统计错误数量
GET /logs-*/_search
{
  "size": 0,
  "query": {
    "terms": { "level": ["ERROR", "FATAL"] }
  },
  "aggs": {
    "by_service": {
      "terms": { "field": "service.keyword", "size": 10 }
    }
  }
}

// 按时间统计错误趋势（每 5 分钟）
GET /logs-*/_search
{
  "size": 0,
  "query": {
    "terms": { "level": ["ERROR", "FATAL"] }
  },
  "aggs": {
    "errors_over_time": {
      "date_histogram": {
        "field": "@timestamp",
        "fixed_interval": "5m"
      }
    }
  }
}

// 查找响应时间最长的请求（Top 5）
GET /logs-nginx-*/_search
{
  "size": 5,
  "sort": [{ "response_time": "desc" }],
  "_source": ["client_ip", "request", "status", "response_time"]
}

// 统计各状态码的请求数量
GET /logs-nginx-*/_search
{
  "size": 0,
  "aggs": {
    "status_codes": {
      "terms": { "field": "status", "size": 10 }
    }
  }
}
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] 三个容器正常运行（Elasticsearch、Logstash、Kibana）
- [ ] Elasticsearch health check 返回 green 或 yellow
- [ ] Logstash Pipeline 成功加载，无报错
- [ ] 示例日志已导入，`_cat/indices` 显示 3 个索引
- [ ] Kibana 可以访问，Index Pattern 已创建
- [ ] Discover 中可以搜索和过滤日志
- [ ] Grok 过滤器正确解析了 Nginx 日志（包含 client_ip、status 等字段）
- [ ] JSON 日志正确解析（包含 level、service、message 等字段）
- [ ] 至少创建了 5 个可视化
- [ ] Dashboard 已保存并展示所有可视化
- [ ] Dev Tools 中的聚合查询返回正确结果

---

## 思考题

1. **Grok 的性能**：Grok 过滤器在大量日志下的性能如何？有哪些优化手段？（提示：预编译 pattern、锚定匹配位置、减少 fallback）

2. **索引生命周期**：本实验每天创建一个索引（`logs-nginx-2024.01.15`）。在生产环境中，如何管理索引的生命周期？（提示：Index Lifecycle Management / ILM）

3. **Logstash vs Filebeat**：本实验直接用 Logstash 读取文件。在实际生产中，为什么通常在应用服务器上部署 Filebeat，再由 Filebeat 发送到 Logstash？

4. **数据建模**：为什么 Nginx 日志和应用日志使用不同的索引？如果所有日志放在同一个索引中，会有什么优缺点？

5. **扩展性**：如果日志量从每天 10 万条增长到每天 1 亿条，ELK Stack 需要做哪些调整？（提示：分片、副本、集群、Kafka 缓冲）

---

## 清理步骤

```bash
# 1. 停止所有容器并删除数据卷
cd ~/elk-lab
docker compose down -v

# 2. 删除项目目录
cd ~
rm -rf ~/elk-lab

# 3. 恢复系统配置（可选）
# sudo sysctl -w vm.max_map_count=262144  # 保留也可

# 4. 验证端口已释放
ss -tlnp | grep -E '9200|5601|5044|9600'

# 5. 检查 Docker 资源占用
docker system df
```
