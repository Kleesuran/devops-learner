# 阿里云成本优化指南

## 核心原则

1. **按量付费优先**：学习阶段绝不包年包月
2. **用完即释放**：实验结束立即清理资源
3. **用最小规格**：2C2G 足够大部分学习场景
4. **善用免费额度**：学生优惠 + 免费试用中心

## 学生免费资源

### 云工开物（高校计划）

| 资源 | 规格 | 时长 | 获取方式 |
|------|------|------|----------|
| 免费 ECS | 2C2G | 1-3 个月 | 学生认证后领取 |
| 免费 OSS | 20GB 标准存储 | 3 个月 | 新用户试用 |

### 免费试用中心

访问 [free.aliyun.com](https://free.aliyun.com/) 查看最新免费试用产品。

常用免费额度：

| 服务 | 免费额度 | 说明 |
|------|----------|------|
| ACK 控制面 | 完全免费 | 仅 Worker 节点/Pod 计费 |
| RAM | 完全免费 | IAM 不收费 |
| VPC | 完全免费 | 网络隔离不收费 |
| CloudMonitor 基础 | 完全免费 | 基础监控指标免费 |
| ACR 个人版 | 有免费额度 | 容器镜像存储 |
| GitHub Actions | 2000 分钟/月 | 免费账户额度 |

## 低成本付费方案

### 当免费额度用完

| 资源 | 配置 | 价格 | 适用阶段 |
|------|------|------|----------|
| 轻量应用服务器 | 2C2G, 40G ESSD, 200M 峰值 | 38 元/年 | 阶段一（Linux/网络） |
| ECS e 系列 | 2C2G, 40G ESSD Entry, 3M | 99 元/年 | 阶段二（Docker/CI） |
| ECS u1 通用型 | 2C4G, 80G ESSD, 5M | 199 元/年 | 阶段三（K8s） |

> e 系列支持「同价续费」，价格可预测。

### ACK Serverless 省钱技巧

ACK Serverless 是 Kubernetes 学习最经济的选择：

- **控制面免费**：集群管理费 0 元
- **按 Pod 计费**：0.00006 元/vCPU/秒
- **无空闲成本**：没有 Pod 运行时不产生费用
- **适合学习**：做实验时启动，做完 destroy

**省钱操作**：
```bash
# 实验结束后清理所有 K8s 资源
kubectl delete all --all -n <your-namespace>

# 或者直接销毁 Terraform 管理的基础设施
terraform destroy
```

## 各阶段成本估算

| 阶段 | 时间 | 所需资源 | 预估费用 |
|------|------|----------|----------|
| 基础筑基 | Day 1-20 | 1 台轻量服务器 | 0-38 元 |
| 容器与 CI/CD | Day 21-40 | 同上 + ACR | 0-10 元 |
| Kubernetes | Day 41-60 | ACK Serverless | 15-60 元 |
| 可观测性与 IaC | Day 61-75 | 以上 + SLS + Prometheus | 20-80 元 |
| 毕业项目 | Day 76-90 | 全栈运行 | 40-160 元 |
| **合计** | **90 天** | | **~150-400 元** |

## 防超支措施

### 1. 设置费用预警

```
阿里云控制台 → 费用 → 费用预警 → 设置月消费预警线
```

建议设置预警线为 **50 元/月**。

### 2. 每日检查资源

```bash
# 查看当前运行的 ECS 实例
aliyun ecs DescribeInstances --Status Running

# 查看当前 ACK 集群
aliyun cs DescribeClustersV1

# 查看当前 SLB 实例
aliyun slb DescribeLoadBalancers
```

### 3. 使用清理脚本

本仓库提供 [cleanup.sh](../scripts/cleanup.sh) 脚本，一键清理学习资源。

### 4. 实验习惯

- 每次实验前用 Terraform 定义资源，实验后 `terraform destroy`
- 不要在控制台手动创建资源（难以追踪和清理）
- 使用按量付费，避免预付费锁定
- 实验日志记录创建了什么资源，方便清理

## 下一步

- 查看服务对照表 → [service-map.md](service-map.md)
- 开始学习 → [Module 01: Linux 进阶](../modules/01-linux-deep-dive/)
