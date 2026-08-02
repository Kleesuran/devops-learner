# Cloud Lab：CloudMonitor 告警

> 预计时间：50 分钟

## 实验目标

在本实验中，你将学习：

- 使用阿里云 CloudMonitor 为 ECS 和 ACK 资源配置监控
- 创建 CPU、内存、磁盘等指标的告警规则
- 配置钉钉 Webhook 实现告警通知
- 创建自定义监控 Dashboard
- 使用云监控 API 批量管理告警规则
- 理解 CloudMonitor 与自建 Prometheus 的区别和适用场景

---

## 前置条件

1. **阿里云账号**：已开通 CloudMonitor 服务（默认免费开通）
2. **ECS 实例**：至少 1 台运行中的 ECS
3. **ACK 集群**（可选）：如果要做 ACK 相关监控
4. **钉钉群**：用于接收告警通知，已创建自定义机器人并获取 Webhook URL
5. **aliyun CLI**：已安装并配置好 AccessKey
6. **RAM 权限**：需要 `AliyunCloudMonitorFullAccess` 权限

验证 CLI：

```bash
aliyun version
aliyun cms DescribeMetricMetaList --PageSize 1 | head -20
```

---

## 详细步骤

### 步骤 1：安装云监控插件

云监控插件采集操作系统级别的详细指标（内存使用率、磁盘使用率等）。

```bash
# SSH 登录 ECS
ssh root@<ECS公网IP>

# 安装云监控插件
ARGUS_VERSION=3.5.9 /bin/bash -c "$(curl -sS https://cms-agent-cn-hangzhou.oss-cn-hangzhou-internal.aliyuncs.com/Argus/agent_install_China.sh)"

# 验证插件状态
/usr/local/cloudmonitor/wrapper/bin/cloudmonitor.sh status

# 预期输出：cloudmonitor is running.
```

也可以在 ECS 控制台批量安装：
ECS 控制台 -> 实例 -> 选择实例 -> 安装/卸载云监控插件

### 步骤 2：创建报警联系人和联系人组

在 CloudMonitor 控制台操作：

1. 登录 [CloudMonitor 控制台](https://cloudmonitor.console.aliyun.com/)
2. 点击 **报警服务** -> **报警联系人**
3. 点击 **创建联系人**：
   - 姓名：`devops-learner`
   - 手机号：你的手机号
   - 邮箱：你的邮箱
   - 启用 Webhook：填入钉钉机器人 Webhook URL
4. 点击 **创建报警联系人组**：
   - 组名：`devops-team`
   - 选择刚创建的联系人

### 步骤 3：创建钉钉机器人

1. 在钉钉群中点击 **群设置** -> **智能群助手** -> **添加机器人**
2. 选择 **自定义（通过 Webhook 接入自定义服务）**
3. 设置机器人名称：`CloudMonitor 告警`
4. 安全设置选择 **自定义关键词**，添加关键词：`告警`
5. 复制 Webhook URL：`https://oapi.dingtalk.com/robot/send?access_token=xxxxx`

### 步骤 4：创建 ECS CPU 告警规则

```bash
# 获取 ECS 实例 ID
INSTANCE_ID=$(aliyun ecs DescribeInstances --RegionId cn-hangzhou \
  --Status Running \
  --output cols=InstanceId rows=Instances.Instance[0] | tr -d ' ')

echo "ECS 实例 ID: ${INSTANCE_ID}"

# 创建 CPU 使用率告警规则
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-CPU-Warning" \
  --Namespace acs_ecs_dashboard \
  --MetricName CPUUtilization \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 80 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou

echo "CPU 告警规则创建成功"
```

参数说明：

| 参数 | 值 | 含义 |
|------|-----|------|
| Namespace | `acs_ecs_dashboard` | ECS 监控命名空间 |
| MetricName | `CPUUtilization` | CPU 使用率 |
| ComparisonOperator | `GreaterThanThreshold` | 大于阈值 |
| Threshold | `80` | 阈值 80% |
| Period | `300` | 检查周期 300 秒（5 分钟） |
| EvaluationCount | `3` | 连续 3 次超过阈值才触发 |

### 步骤 5：创建更多告警规则

```bash
# 内存使用率告警（> 85%）
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-Memory-Warning" \
  --Namespace acs_ecs_dashboard \
  --MetricName memory_usedutilization \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 85 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou

# 磁盘使用率告警（> 80%）
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-Disk-Warning" \
  --Namespace acs_ecs_dashboard \
  --MetricName diskusage_utilization \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 80 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 2 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou

# 磁盘读 IOPS 告警
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-DiskRead-High" \
  --Namespace acs_ecs_dashboard \
  --MetricName DiskReadIOPS \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 5000 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou

# 网络带宽告警（入方向 > 80%）
aliyun cms PutResourceMetricRule \
  --RuleName "ECS-NetworkIn-High" \
  --Namespace acs_ecs_dashboard \
  --MetricName IntranetInRate \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 80000000 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou
```

### 步骤 6：查看和管理告警规则

```bash
# 列出所有告警规则
aliyun cms DescribeMetricRuleList \
  --Namespace acs_ecs_dashboard \
  --PageSize 10 \
  --RegionId cn-hangzhou

# 查看特定规则详情
aliyun cms DescribeMetricRuleList \
  --RuleName "ECS-CPU-Warning" \
  --RegionId cn-hangzhou

# 禁用告警规则
aliyun cms DisableMetricRules \
  --RuleId.1 "rule-id-xxx"

# 启用告警规则
aliyun cms EnableMetricRules \
  --RuleId.1 "rule-id-xxx"

# 删除告警规则
aliyun cms DeleteMetricRules \
  --RuleId.1 "rule-id-xxx"
```

### 步骤 7：配置钉钉 Webhook 通知

在 CloudMonitor 控制台配置报警回调：

1. 进入 **报警服务** -> **报警回调**
2. 点击 **创建报警回调**
3. 配置：
   - 回调类型：**钉钉机器人**
   - Webhook URL：你的钉钉机器人 Webhook 地址
   - 关联联系人组：`devops-team`

或者使用自定义 HTTP 回调处理告警格式：

```bash
# 创建自定义回调（发送到自建 Webhook 服务）
aliyun cms PutEventRuleTargets \
  --RuleName "custom-alert" \
  --Targets.1.HttpURL "http://your-webhook-server/alert" \
  --Targets.1.Id "1"
```

### 步骤 8：测试告警

在 ECS 上制造 CPU 负载触发告警：

```bash
# SSH 到 ECS
ssh root@<ECS公网IP>

# 安装 stress 工具
apt install -y stress

# 制造 CPU 负载（持续 10 分钟）
stress -c $(nproc) --timeout 600 &

echo "CPU 负载已启动，等待 10-15 分钟后检查告警..."
```

等待告警触发（约 10-15 分钟）：

```bash
# 查看告警历史
aliyun cms DescribeSystemEventAttributeList \
  --Namespace acs_ecs_dashboard \
  --StartTime $(date -d '30 minutes ago' +%s)000 \
  --RegionId cn-hangzhou

# 检查钉钉群是否收到告警通知
```

停止负载：

```bash
killall stress
```

### 步骤 9：创建自定义 Dashboard

在 CloudMonitor 控制台创建 Dashboard：

1. 进入 **Dashboard** -> **创建 Dashboard**
2. 名称：`ECS 运维监控`
3. 添加图表：

**图表 1：CPU 使用率**
- 产品：ECS
- 指标：CPU 使用率
- 实例：选择你的 ECS
- 时间范围：最近 1 小时

**图表 2：内存使用率**
- 产品：ECS
- 指标：内存使用率
- 实例：选择你的 ECS

**图表 3：磁盘使用率**
- 产品：ECS
- 指标：磁盘使用率

**图表 4：网络流量**
- 产品：ECS
- 指标：内网流入/流出速率 + 公网流入/流出速率

也可以通过 API 查询监控数据：

```bash
# 查询最近 1 小时的 CPU 使用率
aliyun cms DescribeMetricLast \
  --Namespace acs_ecs_dashboard \
  --MetricName CPUUtilization \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --RegionId cn-hangzhou

# 查询内存使用率
aliyun cms DescribeMetricLast \
  --Namespace acs_ecs_dashboard \
  --MetricName memory_usedutilization \
  --Dimensions "[{\"instanceId\":\"${INSTANCE_ID}\"}]" \
  --RegionId cn-hangzhou
```

### 步骤 10：ACK 集群监控（可选）

如果有 ACK 集群，配置集群级别的告警：

```bash
# 查看 ACK 集群的监控指标
# Namespace: acs_k8s
aliyun cms DescribeMetricMetaList \
  --Namespace acs_k8s \
  --PageSize 50 \
  --RegionId cn-hangzhou

# 创建 Pod 重启次数告警
aliyun cms PutResourceMetricRule \
  --RuleName "ACK-Pod-Restart-High" \
  --Namespace acs_k8s \
  --MetricName pod.restart \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 5 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 2 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou

# 创建节点 CPU 告警
aliyun cms PutResourceMetricRule \
  --RuleName "ACK-Node-CPU-High" \
  --Namespace acs_k8s \
  --MetricName node.cpu.utilization \
  --ComparisonOperator GreaterThanThreshold \
  --Threshold 85 \
  --Statistics Average \
  --Period 300 \
  --EvaluationCount 3 \
  --ContactGroups "devops-team" \
  --RegionId cn-hangzhou
```

### 步骤 11：查看告警统计

```bash
# 查看最近的告警事件
aliyun cms DescribeSystemEventAttributeList \
  --Namespace acs_ecs_dashboard \
  --StartTime $(date -d '24 hours ago' +%s)000 \
  --EndTime $(date +%s)000 \
  --RegionId cn-hangzhou

# 查看告警规则的执行状态
aliyun cms DescribeMetricRuleList \
  --Namespace acs_ecs_dashboard \
  --AlertState ALARM \
  --RegionId cn-hangzhou
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] 云监控插件已安装并运行
- [ ] 报警联系人和联系人组已创建
- [ ] 钉钉机器人已创建，Webhook URL 可用
- [ ] CPU / 内存 / 磁盘告警规则已创建
- [ ] `stress` 测试后，钉钉群收到 CPU 告警通知
- [ ] CloudMonitor Dashboard 已创建，展示 ECS 关键指标
- [ ] 可以通过 CLI 查询监控数据和告警历史
- [ ] ACK 告警规则已创建（如果配置了 ACK）

---

## 思考题

1. **CloudMonitor vs Prometheus**：CloudMonitor 和自建 Prometheus 各有什么优缺点？在什么场景下选择 CloudMonitor，什么场景下选择 Prometheus？两者能否共存？

2. **告警阈值设计**：为什么 CPU 告警设置 80% 而不是 90%？如何根据 SLI/SLO 来设计合理的告警阈值？告警太多（告警疲劳）和告警太少各有什么危害？

3. **EvaluationCount 的作用**：`EvaluationCount=3` 表示连续 3 次超过阈值才触发。如果不设置这个条件，会有什么影响？如何平衡告警的灵敏度和准确性？

4. **通知渠道**：除了钉钉，CloudMonitor 还支持哪些通知方式？在生产环境中，如何设计分级通知策略（如 warning 发邮件、critical 打电话）？

5. **自定义监控**：如果 CloudMonitor 的内置指标不能满足需求（比如需要监控应用的队列长度），如何实现自定义监控？（提示：Custom Metric API）

---

## 清理步骤

```bash
# 1. 删除所有告警规则
# 先获取所有规则 ID
RULE_IDS=$(aliyun cms DescribeMetricRuleList \
  --Namespace acs_ecs_dashboard \
  --PageSize 100 \
  --RegionId cn-hangzhou \
  --output cols=RuleId rows=Alarms.Alarm[] | tr -d ' ')

# 逐个删除（或使用控制台批量删除）
for rule_id in $RULE_IDS; do
  aliyun cms DeleteMetricRules --RuleId.1 "$rule_id"
  echo "已删除规则: $rule_id"
done

# 2. 停止 stress 进程（如果还在运行）
ssh root@<ECS公网IP> "killall stress 2>/dev/null" || true

# 3. 在控制台清理：
#    - 删除报警联系人组
#    - 删除报警回调
#    - 删除自定义 Dashboard
#    - 删除钉钉机器人（可选）

# 4. 验证清理完成
aliyun cms DescribeMetricRuleList \
  --Namespace acs_ecs_dashboard \
  --PageSize 10 \
  --RegionId cn-hangzhou
# 应该返回空列表
```
