# 阿里云账号注册与学生认证

## 注册流程

### 1. 注册阿里云账号

1. 访问 [阿里云官网](https://www.aliyun.com/)
2. 点击右上角「免费注册」
3. 使用手机号注册（推荐使用与学信网一致的手机号）
4. 设置密码并完成邮箱验证

### 2. 实名认证

阿里云要求所有用户完成实名认证才能购买和使用云资源。

1. 登录后进入「账号管理」→「实名认证」
2. 选择「个人认证」
3. 支持支付宝扫脸认证（最快）或身份证上传
4. 认证通常在几分钟内完成

### 3. 学生认证（重要！）

学生认证后可以领取免费云资源，是省钱的关键。

**认证方式**：

1. **阿里云高校计划（云工开物）**
   - 访问 [阿里云高校计划](https://university.aliyun.com/)
   - 使用学信网验证码或 .edu 邮箱完成学生身份验证
   - 认证后可领取免费 ECS 实例（通常为 2C2G，1-3 个月）

2. **阿里云校园大使**
   - 部分时期有额外优惠活动
   - 关注阿里云开发者社区获取最新信息

**注意事项**：
- 学生优惠通常限新用户（首次购买）
- 免费 ECS 到期后需手动释放，否则可能转为按量付费
- 保留好学生认证截图，部分优惠需要截图证明

## 基础工具安装

### 阿里云 CLI

```bash
# macOS
brew install aliyun-cli

# Linux (x86_64)
curl -LO https://aliyuncli.alicdn.com/aliyun-cli-linux-latest-amd64.tgz
tar -xzf aliyun-cli-linux-latest-amd64.tgz
sudo mv aliyun /usr/local/bin/

# 配置
aliyun configure
# 输入 AccessKey ID、AccessKey Secret、Region（推荐 cn-hangzhou）
```

> 也可以运行本仓库的 [setup-aliyun-cli.sh](../scripts/setup-aliyun-cli.sh) 脚本自动安装。

### kubectl

```bash
# macOS
brew install kubectl

# Linux
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
```

### Terraform

```bash
# macOS
brew install terraform

# Linux
curl -LO https://releases.hashicorp.com/terraform/1.9.0/terraform_1.9.0_linux_amd64.zip
unzip terraform_1.9.0_linux_amd64.zip
sudo mv terraform /usr/local/bin/
```

### Docker

```bash
# macOS: 安装 Docker Desktop
# https://www.docker.com/products/docker-desktop/

# Linux (Ubuntu/Debian)
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER
```

## 第一个实验：创建 ECS 实例

完成账号注册后，创建你的第一台云服务器：

1. 登录阿里云控制台
2. 进入「云服务器 ECS」
3. 点击「创建实例」
4. 推荐配置：
   - **付费模式**：按量付费（学习用，随时释放）
   - **地域**：华东1（杭州）或华北2（北京）
   - **实例规格**：ecs.e-c1m1.large（2C2G，经济型）
   - **镜像**：Alibaba Cloud Linux 3 或 CentOS 7
   - **存储**：40G ESSD Entry
   - **网络**：创建新 VPC，分配公网 IP（1-5Mbps）
   - **安全组**：开放 22（SSH）、80（HTTP）、443（HTTPS）
5. 设置 root 密码或 SSH 密钥对
6. 创建完成后，用 SSH 连接：

```bash
ssh root@<你的ECS公网IP>
```

> 实验完毕后记得释放实例，避免持续计费。

## 下一步

- 了解如何省钱 → [cost-optimization.md](cost-optimization.md)
- 查看服务对照表 → [service-map.md](service-map.md)
- 开始学习 → [Module 01: Linux 进阶](../modules/01-linux-deep-dive/)
