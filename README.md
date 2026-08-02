# DevOps Learner - 90 天 DevOps 学习路线

> 面向中国 CS 应届毕业生的 DevOps 实战教程，学完胜任基础运维/SRE 岗位。

## 目标读者

- 计算机科学或相关专业应届毕业生
- 了解基本编程概念，用过 Linux 终端，有计算机网络基础
- 目标岗位：运维工程师、SRE、DevOps 工程师、云平台工程师

## 学习路线总览

```
阶段一：基础筑基（Day 1-20）
├── Module 01: Linux 进阶          [7 天]
├── Module 02: Shell 脚本与自动化   [5 天]
├── Module 03: Git 高级工作流       [4 天]
└── Module 04: 网络基础             [4 天]

阶段二：容器化与 CI/CD（Day 21-40）
├── Module 05: Docker 容器化        [7 天]
├── Module 06: Docker Compose       [4 天]
└── Module 07: GitHub Actions CI/CD [9 天]

阶段三：Kubernetes（Day 41-60）
├── Module 08: Kubernetes 核心      [12 天]
└── Module 09: 阿里云 ACK 实战      [8 天]

阶段四：可观测性与 IaC（Day 61-75）
├── Module 10: Terraform IaC        [7 天]
├── Module 11: Ansible 配置管理     [5 天]
├── Module 12: 监控体系             [4 天]
└── Module 13: 日志体系             [4 天]

阶段五：毕业项目（Day 76-90）
└── Module 14: 综合实战项目          [15 天]
```

## 如何使用本仓库

### 学习模式

每个模块按以下结构组织：

```
modules/XX-模块名/
├── README.md        # 主教程（概念讲解 + 操作步骤）
├── labs/            # 动手实验（逐步指导）
├── cloud-lab/       # 阿里云实战实验
└── checkpoint.md    # 自测清单（学完后自检）
```

**推荐流程**：
1. 阅读 `README.md` 理解概念
2. 完成 `labs/` 中的动手实验
3. 完成 `cloud-lab/` 中的阿里云实验
4. 用 `checkpoint.md` 自测掌握程度
5. 通过后进入下一模块

### 前置准备

1. 注册阿里云账号并完成学生认证（见 [cloud-guide/account-setup.md](cloud-guide/account-setup.md)）
2. 了解省钱策略（见 [cloud-guide/cost-optimization.md](cloud-guide/cost-optimization.md)）
3. 安装基础工具：Git、VS Code、SSH 客户端、阿里云 CLI

## 阿里云服务对照表

本仓库以阿里云为主要实验平台，同时标注 AWS 等价服务，方便知识迁移。

详见 [cloud-guide/service-map.md](cloud-guide/service-map.md)。

| 领域 | 阿里云 | AWS |
|------|--------|-----|
| 计算 | ECS | EC2 |
| 容器编排 | ACK | EKS |
| 镜像仓库 | ACR | ECR |
| 对象存储 | OSS | S3 |
| 负载均衡 | SLB/ALB | ELB/ALB |
| 身份认证 | RAM | IAM |
| 监控 | CloudMonitor | CloudWatch |
| 日志 | SLS | CloudWatch Logs |

## 成本估算

90 天学习总成本约 **150-400 元人民币**：

| 阶段 | 预估月费 |
|------|----------|
| 基础（Linux/网络） | ~3 元/月 |
| 容器与 CI/CD | ~3-5 元/月 |
| Kubernetes | ~15-30 元/月 |
| 监控与 IaC | ~20-40 元/月 |
| 毕业项目 | ~40-80 元/月 |

学生认证可领取免费 ECS，详见 [cloud-guide/cost-optimization.md](cloud-guide/cost-optimization.md)。

## 模块列表

| # | 模块 | 阶段 | 预计天数 | 核心技能 |
|---|------|------|----------|----------|
| 01 | [Linux 进阶](modules/01-linux-deep-dive/) | 一 | 7 | systemd、权限、存储、进程管理 |
| 02 | [Shell 脚本](modules/02-shell-scripting/) | 一 | 5 | Bash、awk/sed、cron、自动化 |
| 03 | [Git 工作流](modules/03-git-workflow/) | 一 | 4 | rebase、PR、branch protection |
| 04 | [网络基础](modules/04-networking/) | 一 | 4 | TCP/IP、DNS、VPC、防火墙 |
| 05 | [Docker](modules/05-docker/) | 二 | 7 | 镜像构建、容器网络、安全 |
| 06 | [Docker Compose](modules/06-docker-compose/) | 二 | 4 | 多容器编排、开发环境 |
| 07 | [GitHub Actions](modules/07-github-actions/) | 二 | 9 | CI/CD 流水线、OIDC |
| 08 | [Kubernetes](modules/08-kubernetes/) | 三 | 12 | Pod、Service、HPA、RBAC |
| 09 | [阿里云 ACK](modules/09-k8s-alicloud-ack/) | 三 | 8 | ACK Serverless、Helm、ALB |
| 10 | [Terraform](modules/10-terraform/) | 四 | 7 | HCL、Module、State 管理 |
| 11 | [Ansible](modules/11-ansible/) | 四 | 5 | Playbook、Role、动态 Inventory |
| 12 | [监控体系](modules/12-monitoring/) | 四 | 4 | Prometheus、Grafana、告警 |
| 13 | [日志体系](modules/13-logging/) | 四 | 4 | SLS、ELK、日志分析 |
| 14 | [毕业项目](modules/14-capstone/) | 五 | 15 | 全栈云原生部署流水线 |

## 参考资料

- [中英术语对照表](reference/glossary.md)
- [常用命令速查](reference/cheatsheet.md)
- [常见问题排查](reference/troubleshooting.md)

## AI 导师模式

本仓库内置 AI 导师系统，可以根据你的学习进度动态调整教学节奏。AI 会像一个耐心的高级同事，用苏格拉底式提问引导你思考，而不是直接给答案。

### 快速开始

1. 确保已安装支持 `CLAUDE.md` 的 AI 编程助手（如 QoderCN）
2. 在仓库根目录启动 AI 助手
3. 输入 `/start` 开始学习会话

### 可用命令

| 命令 | 说明 |
|------|------|
| `/start` 或 `/learn` | 开始或恢复学习会话，从当前位置继续 |
| `/progress` | 查看可视化进度报告（进度条 + 分数 + 待复习列表） |
| `/checkpoint` | 对当前模块进行交互式口试评估 |
| `/review` | 复习薄弱知识点 |
| `/skip <模块号>` | 跳到指定模块（会检查前置知识） |

### 动态节奏调整

AI 会根据你的 Checkpoint 得分自动调整教学节奏：

- **快速模式**（连续 2 次 ≥ 85%）：减少示例，让你独立探索实验
- **标准模式**（65-84%）：正常教学流程
- **慢速模式**（< 65%）：更多类比和示例，逐步引导，必要时回溯前置模块

### 学习流程

每个模块推荐按以下顺序进行：

```
阅读 README.md → 完成 labs/ 实验 → 完成 cloud-lab/ → Checkpoint 评估
```

AI 导师会在每个阶段提供针对性指导，并在 Checkpoint 后根据你的表现推荐下一步行动。

## License

MIT
