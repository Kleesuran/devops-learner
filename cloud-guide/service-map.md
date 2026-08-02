# 阿里云 ↔ AWS 服务对照表

本仓库以阿里云为主要实验平台。为帮助知识迁移，以下列出阿里云服务与 AWS 等价服务的对照关系。

> 掌握一个云平台的技能可以迁移到其他平台，核心概念是相通的。

## 核心服务对照

### 计算与容器

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| 云服务器 | ECS (Elastic Compute Service) | EC2 (Elastic Compute Cloud) | 虚拟服务器实例 |
| 容器编排 | ACK (Alibaba Container Service for Kubernetes) | EKS (Elastic Kubernetes Service) | 托管 Kubernetes |
| 容器编排 (Serverless) | ACK Serverless | EKS on Fargate | 无节点 K8s |
| 镜像仓库 | ACR (Alibaba Container Registry) | ECR (Elastic Container Registry) | 容器镜像存储与分发 |
| 函数计算 | FC (Function Compute) | Lambda | Serverless 函数 |

### 网络

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| 虚拟网络 | VPC (Virtual Private Cloud) | VPC | 网络隔离 |
| 子网 | vSwitch | Subnet | 子网划分 |
| 安全组 | Security Group | Security Group | 实例级防火墙 |
| 网络 ACL | Network ACL | Network ACL | 子网级防火墙 |
| 经典负载均衡 | CLB (Classic Load Balancer) | CLB (Classic Load Balancer) | 四层负载均衡 |
| 应用负载均衡 | ALB (Application Load Balancer) | ALB (Application Load Balancer) | 七层负载均衡 |
| 网络负载均衡 | NLB (Network Load Balancer) | NLB (Network Load Balancer) | 高性能四层负载均衡 |
| DNS 解析 | 云解析 DNS | Route 53 | 域名解析服务 |
| CDN | 阿里云 CDN | CloudFront | 内容分发网络 |
| 弹性公网 IP | EIP (Elastic IP Address) | EIP (Elastic IP) | 独立公网 IP |
| NAT 网关 | NAT Gateway | NAT Gateway | 私有网络出站访问 |
| VPN | VPN Gateway | VPN Gateway | 站点到站点 VPN |
| 专线 | 高速通道 (Express Connect) | Direct Connect | 专线接入 |

### 存储

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| 对象存储 | OSS (Object Storage Service) | S3 (Simple Storage Service) | 无限扩展的对象存储 |
| 文件存储 | NAS (Network Attached Storage) | EFS (Elastic File System) | 共享文件系统 |
| 块存储 | 云盘 (Cloud Disk / ESSD) | EBS (Elastic Block Store) | 挂载到实例的磁盘 |
| 归档存储 | 归档存储 (Archive) | Glacier | 长期归档 |

### 数据库

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| 关系数据库 | RDS (MySQL/PostgreSQL/SQL Server) | RDS | 托管关系数据库 |
| 云原生数据库 | PolarDB | Aurora | 云原生分布式数据库 |
| 缓存 | Tair (云数据库 Redis 版) | ElastiCache | 内存缓存 |
| NoSQL | Lindorm / Tablestore | DynamoDB | NoSQL 数据库 |

### 安全与身份

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| 身份认证 | RAM (Resource Access Management) | IAM (Identity and Access Management) | 用户/角色/权限管理 |
| 密钥管理 | KMS (Key Management Service) | KMS | 密钥托管与加密 |
| 证书管理 | SSL 证书服务 | ACM (Certificate Manager) | TLS 证书管理 |
| 安全中心 | 云安全中心 (Security Center) | GuardDuty + Security Hub | 威胁检测与安全态势 |
| WAF | Web 应用防火墙 (WAF) | WAF | Web 应用防护 |
| DDoS 防护 | DDoS 高防 | Shield | DDoS 防护 |

### 监控与可观测性

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| 基础监控 | CloudMonitor (云监控) | CloudWatch | 基础设施指标与告警 |
| 应用监控 | ARMS (Application Real-Time Monitoring) | X-Ray / Application Signals | APM 应用性能监控 |
| 日志服务 | SLS (Simple Log Service) | CloudWatch Logs | 集中日志采集与分析 |
| Prometheus | ARMS Prometheus | Amazon Managed Prometheus | 托管 Prometheus |
| Grafana | ARMS Grafana | Amazon Managed Grafana | 托管 Grafana |
| 链路追踪 | ARMS 链路追踪 | X-Ray | 分布式追踪 |

### DevOps 与 IaC

| 领域 | 阿里云 | AWS | 说明 |
|------|--------|-----|------|
| IaC | Terraform (alicloud provider) | Terraform (aws provider) | 基础设施即代码 |
| 配置管理 | OOS (运维编排) | Systems Manager | 自动化运维 |
| CI/CD | 云效 (Flow) | CodePipeline | 原生 CI/CD（本仓库使用 GitHub Actions） |
| 代码托管 | 云效 (Codeup) | CodeCommit | 代码仓库（本仓库使用 GitHub） |
| 制品仓库 | 云效 (Packages) | CodeArtifact | 制品管理 |

## 关键差异说明

### RAM vs IAM

- 阿里云 RAM 的 Policy 语法与 AWS IAM 类似，但有一些差异
- 阿里云支持「STS (Security Token Service)」临时凭证，类似 AWS STS
- 阿里云 AccessKey 分为主账号 AccessKey 和 RAM 用户 AccessKey，**强烈建议使用 RAM 用户**

### OSS vs S3

- 基本操作（PUT/GET/DELETE）概念一致
- OSS 的 Bucket 命名规则略有不同（需全局唯一）
- OSS 的权限控制支持 Bucket Policy 和 RAM Policy 两种方式

### ACK vs EKS

- 都是托管 K8s，核心 API 完全一致
- ACK Serverless 类似 EKS on Fargate，但计费模型不同
- ACK 默认集成阿里云 SLS 日志采集，EKS 需要额外配置

### Terraform Provider 差异

```hcl
# 阿里云
provider "alicloud" {
  region     = "cn-hangzhou"
  access_key = var.access_key
  secret_key = var.secret_key
}

# AWS
provider "aws" {
  region = "us-east-1"
}
```

资源类型命名不同，但概念一致：

```hcl
# 阿里云 ECS
resource "alicloud_instance" "web" {
  instance_type   = "ecs.e-c1m1.large"
  image_id        = "aliyun_3_x64_20G_alibase_20231221.vhd"
  security_groups = [alicloud_security_group.default.id]
}

# AWS EC2
resource "aws_instance" "web" {
  instance_type   = "t3.micro"
  ami             = "ami-0c55b159cbfafe1f0"
  vpc_security_group_ids = [aws_security_group.default.id]
}
```

## 下一步

- 开始学习 → [Module 01: Linux 进阶](../modules/01-linux-deep-dive/)
- 回到总览 → [README](../README.md)
