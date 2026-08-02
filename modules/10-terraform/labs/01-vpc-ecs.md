# 实验：Terraform 搭建 VPC + ECS

> 预计时间：60 分钟

## 实验目标

在本实验中，你将学习：

- 编写 Terraform 配置文件，使用 alicloud Provider 创建完整的云上基础设施
- 创建 VPC、vSwitch、Security Group、Security Group Rule 和 ECS 实例
- 使用 Variable 参数化配置，使用 Output 暴露关键信息
- 使用 Data Source 查询最新的 Ubuntu 镜像
- 掌握 `terraform init / plan / apply / output / destroy` 完整工作流
- 理解 State 文件的作用，学会查看和管理本地 State

---

## 前置条件

1. **阿里云账号**：已开通 ECS 服务，账户余额充足（实验完成后会销毁资源，费用极低）
2. **AccessKey**：已创建 RAM 子账号并授予 `AliyunVPCFullAccess` + `AliyunECSFullAccess` 权限，获取 AccessKey ID 和 Secret
3. **Terraform**：本地已安装 Terraform >= 1.0（[下载地址](https://developer.hashicorp.com/terraform/downloads)）
4. **SSH 密钥对**（可选）：用于登录 ECS，也可使用密码

验证安装：

```bash
terraform version
# Terraform v1.x.x
```

---

## 详细步骤

### 步骤 1：创建项目目录

```bash
mkdir -p ~/terraform-lab/vpc-ecs && cd ~/terraform-lab/vpc-ecs
```

创建以下文件结构：

```
vpc-ecs/
├── versions.tf       # Provider 版本约束
├── variables.tf      # 输入变量定义
├── main.tf           # 核心资源配置
├── outputs.tf        # 输出值定义
└── terraform.tfvars  # 变量赋值（不提交 Git）
```

### 步骤 2：编写 versions.tf

定义 Terraform 版本和 alicloud Provider：

```hcl
# versions.tf
terraform {
  required_version = ">= 1.0"

  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 1.230"
    }
  }
}
```

### 步骤 3：编写 variables.tf

定义所有可配置的输入变量：

```hcl
# variables.tf

variable "region" {
  description = "阿里云地域"
  type        = string
  default     = "cn-hangzhou"
}

variable "environment" {
  description = "环境标识（dev / staging / prod）"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment 必须是 dev、staging 或 prod"
  }
}

variable "vpc_cidr" {
  description = "VPC 网段"
  type        = string
  default     = "10.0.0.0/8"
}

variable "vswitch_cidr" {
  description = "vSwitch 网段（必须是 VPC 网段的子集）"
  type        = string
  default     = "10.1.0.0/16"
}

variable "zone_id" {
  description = "可用区 ID"
  type        = string
  default     = "cn-hangzhou-h"
}

variable "instance_type" {
  description = "ECS 实例规格"
  type        = string
  default     = "ecs.g6.large"
}

variable "instance_count" {
  description = "ECS 实例数量"
  type        = number
  default     = 1
}

variable "disk_size" {
  description = "系统盘大小（GB）"
  type        = number
  default     = 40
}

variable "ecs_password" {
  description = "ECS 登录密码"
  type        = string
  sensitive   = true
  default     = ""
}
```

### 步骤 4：编写 main.tf

这是核心配置文件，定义所有云资源：

```hcl
# main.tf

# ============================================================
# Provider 配置
# ============================================================
provider "alicloud" {
  region = var.region
  # AccessKey 通过环境变量传入：
  #   export ALICLOUD_ACCESS_KEY="your-key"
  #   export ALICLOUD_SECRET_KEY="your-secret"
}

# ============================================================
# Data Source：查询最新 Ubuntu 镜像
# ============================================================
data "alicloud_images" "ubuntu" {
  owners      = "system"
  name_regex  = "^ubuntu_22"
  most_recent = true
}

# 查询可用区信息（验证实例规格在该可用区可用）
data "alicloud_zones" "default" {
  available_resource_creation = "VSwitch"
  available_instance_type     = var.instance_type
}

# ============================================================
# VPC
# ============================================================
resource "alicloud_vpc" "main" {
  vpc_name   = "${var.environment}-vpc"
  cidr_block = var.vpc_cidr

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ============================================================
# vSwitch
# ============================================================
resource "alicloud_vswitch" "main" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = var.vswitch_cidr
  zone_id      = var.zone_id
  vswitch_name = "${var.environment}-vswitch"

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ============================================================
# Security Group
# ============================================================
resource "alicloud_security_group" "web" {
  name        = "${var.environment}-web-sg"
  vpc_id      = alicloud_vpc.main.id
  description = "Web server security group - managed by Terraform"

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# 入方向规则：允许 SSH
resource "alicloud_security_group_rule" "allow_ssh" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "22/22"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  description       = "Allow SSH access"
  priority          = 1
}

# 入方向规则：允许 HTTP
resource "alicloud_security_group_rule" "allow_http" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "80/80"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  description       = "Allow HTTP access"
  priority          = 1
}

# 入方向规则：允许 HTTPS
resource "alicloud_security_group_rule" "allow_https" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "443/443"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  description       = "Allow HTTPS access"
  priority          = 1
}

# ============================================================
# ECS 实例
# ============================================================
resource "alicloud_instance" "web" {
  count = var.instance_count

  instance_name   = "${var.environment}-web-${count.index}"
  instance_type   = var.instance_type
  image_id        = data.alicloud_images.ubuntu.images[0].id
  vswitch_id      = alicloud_vswitch.main.id
  security_groups = [alicloud_security_group.web.id]

  # 公网访问
  internet_max_bandwidth_out = 5

  # 系统盘
  system_disk_category = "cloud_essd"
  system_disk_size     = var.disk_size

  # 密码（如果设置了的话）
  password = var.ecs_password != "" ? var.ecs_password : null

  tags = {
    Environment = var.environment
    Role        = "web"
    ManagedBy   = "terraform"
    Name        = "${var.environment}-web-${count.index}"
  }
}
```

### 步骤 5：编写 outputs.tf

定义实验完成后需要输出的关键信息：

```hcl
# outputs.tf

output "vpc_id" {
  description = "VPC ID"
  value       = alicloud_vpc.main.id
}

output "vswitch_id" {
  description = "vSwitch ID"
  value       = alicloud_vswitch.main.id
}

output "security_group_id" {
  description = "Security Group ID"
  value       = alicloud_security_group.web.id
}

output "instance_ids" {
  description = "ECS 实例 ID 列表"
  value       = alicloud_instance.web[*].id
}

output "public_ips" {
  description = "ECS 公网 IP 列表"
  value       = alicloud_instance.web[*].public_ip
}

output "private_ips" {
  description = "ECS 内网 IP 列表"
  value       = alicloud_instance.web[*].private_ip
}

output "image_id_used" {
  description = "使用的镜像 ID"
  value       = data.alicloud_images.ubuntu.images[0].id
}
```

### 步骤 6：编写 terraform.tfvars

为变量赋具体的值（此文件包含敏感信息，不要提交到 Git）：

```hcl
# terraform.tfvars
region         = "cn-hangzhou"
environment    = "dev"
vpc_cidr       = "10.0.0.0/8"
vswitch_cidr   = "10.1.0.0/16"
zone_id        = "cn-hangzhou-h"
instance_type  = "ecs.g6.large"
instance_count = 1
disk_size      = 40
ecs_password   = "YourStrongP@ssw0rd!"
```

### 步骤 7：配置 Provider 认证

设置环境变量（推荐方式）：

```bash
export ALICLOUD_ACCESS_KEY="your-access-key-id"
export ALICLOUD_SECRET_KEY="your-access-key-secret"
export ALICLOUD_REGION="cn-hangzhou"
```

### 步骤 8：初始化 Terraform

```bash
terraform init
```

预期输出：

```
Initializing the backend...
Initializing provider plugins...
- Finding aliyun/alicloud versions matching "~> 1.230"...
- Installing aliyun/alicloud v1.230.0...
- Installed aliyun/alicloud v1.230.0

Terraform has been successfully initialized!
```

此时目录中会生成 `.terraform/` 和 `.terraform.lock.hcl`。

### 步骤 9：预览变更（Plan）

```bash
terraform plan
```

这一步会显示 Terraform 将要执行的操作，但不会真正创建资源。你会看到类似：

```
Plan: 7 to add, 0 to change, 0 to destroy.

Changes to Outputs:
  + instance_ids = [
      + (known after apply),
    ]
  + public_ips   = [
      + (known after apply),
    ]
  ...
```

`+` 表示将创建新资源。

### 步骤 10：创建资源（Apply）

```bash
terraform apply
```

输入 `yes` 确认。Terraform 将按依赖顺序创建资源：

1. VPC
2. vSwitch（依赖 VPC）
3. Security Group（依赖 VPC）
4. Security Group Rules（依赖 Security Group）
5. ECS 实例（依赖 vSwitch 和 Security Group）

等待几分钟后，输出：

```
Apply complete! Resources: 7 added, 0 changed, 0 destroyed.

Outputs:
instance_ids = ["i-bp1xxxxxxxxxxxxx"]
public_ips   = ["47.xxx.xxx.xxx"]
vpc_id       = "vpc-bp1xxxxxxxxxxxxx"
```

### 步骤 11：查看输出和 State

```bash
# 查看所有输出
terraform output

# 查看特定输出
terraform output public_ips

# 查看 State 中的资源列表
terraform state list

# 查看某个资源的详细 State
terraform state show alicloud_instance.web[0]
```

### 步骤 12：验证资源

```bash
# 使用输出的公网 IP SSH 登录
ssh root@$(terraform output -raw public_ips[0])

# 或者通过阿里云 CLI 验证
aliyun ecs DescribeInstances --RegionId cn-hangzhou \
  --InstanceIds '["i-bp1xxxxxxxxxxxxx"]'
```

### 步骤 13：尝试修改配置

修改 `variables.tf` 中的 `instance_count` 默认值为 2：

```hcl
variable "instance_count" {
  description = "ECS 实例数量"
  type        = number
  default     = 2
}
```

再次执行：

```bash
terraform plan
```

观察输出中 `+ 1 to add`，表示将新增一台 ECS。执行 `terraform apply` 后验证。

### 步骤 14：销毁资源

实验完成后，务必销毁所有资源以避免费用：

```bash
terraform destroy
```

输入 `yes` 确认。Terraform 将按依赖的反向顺序销毁所有资源。

```
Destroy complete! Resources: 8 destroyed.
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] `terraform init` 成功下载 alicloud Provider
- [ ] `terraform plan` 显示正确的资源变更计划（7 个资源）
- [ ] `terraform apply` 成功创建所有资源
- [ ] `terraform output` 显示 VPC ID、ECS 公网 IP 等信息
- [ ] `terraform state list` 列出所有已创建的资源
- [ ] 可以通过 SSH 登录到 ECS 实例
- [ ] `terraform destroy` 成功销毁所有资源
- [ ] 在阿里云控制台确认资源已全部删除

---

## 思考题

1. **依赖关系**：在 `main.tf` 中，`alicloud_vswitch` 引用了 `alicloud_vpc.main.id`。如果去掉这个引用会怎样？Terraform 是如何处理资源间依赖的？

2. **count vs for_each**：本实验使用 `count` 创建多台 ECS。如果改用 `for_each`，配置会有什么变化？各自适合什么场景？

3. **Data Source 的价值**：为什么我们用 `data "alicloud_images"` 查询镜像，而不是直接硬编码一个镜像 ID？这样做有什么好处？

4. **State 安全**：本地 `terraform.tfstate` 文件中包含了哪些敏感信息？为什么不能把它提交到 Git？在实际项目中应该如何管理 State？

5. **幂等性**：连续执行两次 `terraform apply`，第二次会发生什么？这体现了 Terraform 的什么特性？

---

## 清理步骤

```bash
# 1. 确保所有资源已销毁
terraform destroy -auto-approve

# 2. 验证资源已清理
terraform state list
# 应该为空

# 3. 删除本地工作目录（可选）
cd ~
rm -rf ~/terraform-lab/vpc-ecs

# 4. 清除环境变量（可选）
unset ALICLOUD_ACCESS_KEY
unset ALICLOUD_SECRET_KEY
unset ALICLOUD_REGION

# 5. 在阿里云控制台再次确认：
#    - VPC 列表中对应 VPC 已删除
#    - ECS 列表中对应实例已释放
#    - 安全组已清理
```
