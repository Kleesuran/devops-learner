# DevOps 中英术语对照表

> 本仓库以中文为主、关键术语保留英文。此表帮助理解术语含义和对应关系。

## 基础概念

| 英文 | 中文 | 说明 |
|------|------|------|
| DevOps | 开发运维一体化 | Development + Operations 的组合词 |
| SRE | 站点可靠性工程 | Site Reliability Engineering |
| CI/CD | 持续集成/持续交付 | Continuous Integration / Continuous Delivery (or Deployment) |
| IaC | 基础设施即代码 | Infrastructure as Code |
| SLI | 服务级别指标 | Service Level Indicator |
| SLO | 服务级别目标 | Service Level Objective |
| SLA | 服务级别协议 | Service Level Agreement |
| MTTR | 平均恢复时间 | Mean Time To Recovery |
| MTBF | 平均故障间隔 | Mean Time Between Failures |
| RTO | 恢复时间目标 | Recovery Time Objective |
| RPO | 恢复点目标 | Recovery Point Objective |

## 基础设施

| 英文 | 中文 | 说明 |
|------|------|------|
| Instance | 实例 | 一台云服务器或一个服务实例 |
| Region | 地域 | 数据中心所在的地理区域 |
| Availability Zone (AZ) | 可用区 | 同一地域内隔离的数据中心 |
| VPC | 虚拟私有云 | Virtual Private Cloud |
| Subnet | 子网 | VPC 内的网络分段 |
| Security Group | 安全组 | 虚拟防火墙规则集 |
| Load Balancer | 负载均衡器 | 流量分发器 |
| Auto Scaling | 弹性伸缩 | 根据负载自动增减资源 |
| Bastion Host | 堡垒机 | 用于安全访问内网资源的跳板机 |
| Elastic IP (EIP) | 弹性公网 IP | 可动态绑定的独立公网 IP |

## 容器与编排

| 英文 | 中文 | 说明 |
|------|------|------|
| Container | 容器 | 轻量级、可移植的运行环境 |
| Image | 镜像 | 容器的只读模板 |
| Dockerfile | Dockerfile | 构建镜像的声明文件 |
| Registry | 镜像仓库 | 存储和分发镜像的服务 |
| Pod | Pod | K8s 最小调度单元，包含一个或多个容器 |
| Deployment | 部署 | K8s 中管理 Pod 副本集的控制器 |
| Service | 服务 | K8s 中暴露 Pod 的网络抽象 |
| Ingress | 入口 | K8s 中管理外部访问的规则 |
| ConfigMap | 配置字典 | K8s 中存储非敏感配置的对象 |
| Secret | 密钥 | K8s 中存储敏感数据的对象 |
| Namespace | 命名空间 | K8s 中的逻辑隔离单元 |
| Helm Chart | Helm 图表 | K8s 的包管理器打包格式 |
| Node | 节点 | K8s 集群中的一台工作机器 |
| Cluster | 集群 | K8s 的完整运行环境 |
| Control Plane | 控制面 | K8s 的管理组件集合 |
| Worker Node | 工作节点 | 运行应用 Pod 的节点 |

## CI/CD

| 英文 | 中文 | 说明 |
|------|------|------|
| Pipeline | 流水线 | CI/CD 的自动化流程 |
| Stage | 阶段 | 流水线中的逻辑分组 |
| Job | 作业 | 阶段中的具体执行单元 |
| Step | 步骤 | 作业中的单个操作 |
| Artifact | 制品 | 构建过程的产出物 |
| Runner | 运行器 | 执行 CI/CD 任务的工作节点 |
| Webhook | Webhook | 事件触发的 HTTP 回调 |
| OIDC | 开放身份连接 | OpenID Connect，用于免密钥认证 |
| Rollback | 回滚 | 恢复到上一个版本 |
| Blue-Green Deployment | 蓝绿部署 | 通过切换流量实现零停机发布 |
| Canary Release | 金丝雀发布 | 先向少量用户发布新版本 |

## 监控与可观测性

| 英文 | 中文 | 说明 |
|------|------|------|
| Metrics | 指标 | 可聚合的数值型时间序列数据 |
| Logs | 日志 | 离散的事件记录 |
| Traces | 链路追踪 | 请求在分布式系统中的路径 |
| Alert | 告警 | 当指标超过阈值时的通知 |
| Dashboard | 仪表盘 | 数据可视化面板 |
| PromQL | Prometheus 查询语言 | Prometheus 的数据查询语法 |
| Retention | 数据保留 | 数据保存的时间长度 |
| Sampling | 采样 | 只记录部分数据以减少开销 |

## 网络

| 英文 | 中文 | 说明 |
|------|------|------|
| DNS | 域名系统 | Domain Name System |
| TLS/SSL | 传输层安全 | 加密通信协议 |
| Certificate | 证书 | 用于 TLS 的数字证书 |
| Firewall | 防火墙 | 网络访问控制 |
| NAT | 网络地址转换 | Network Address Translation |
| CIDR | 无类域间路由 | 网络地址分配方式 |
| Bandwidth | 带宽 | 网络传输能力 |
| Latency | 延迟 | 数据传输的时间延迟 |
| Throughput | 吞吐量 | 单位时间传输的数据量 |

## 下一步

- 回到总览 → [README](../README.md)
