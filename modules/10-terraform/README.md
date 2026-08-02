# Module 10: Terraform IaC - 基础设施即代码

> 预计学习时间：7 天

## 目录

- [10.1 IaC 概念与优势](#101-iac-概念与优势)
- [10.2 HCL 语法基础](#102-hcl-语法基础)
- [10.3 Provider 概念](#103-provider-概念)
- [10.4 Resource 和 Data Source](#104-resource-和-data-source)
- [10.5 Variable 和 Output](#105-variable-和-output)
- [10.6 Module 设计](#106-module-设计)
- [10.7 State 管理](#107-state-管理)
- [10.8 Workspace 与环境隔离](#108-workspace-与环境隔离)
- [10.9 Terraform import](#109-terraform-import)
- [10.10 最佳实践](#1010-最佳实践)
- [实验](#实验)

---

## 10.1 IaC 概念与优势

### 什么是 IaC

**Infrastructure as Code（IaC，基础设施即代码）** 是使用配置文件（代码）来定义和管理基础设施的实践。
传统方式是通过云控制台手动点击创建资源，而 IaC 将这些配置写成代码，可以版本控制、复用、自动化。

### 为什么不用控制台点击

**手动方式的问题**：

| 控制台操作 | IaC 方式 |
|-----------|---------|
| 不可追溯 | 所有变更有 Git 记录 |
| 不可复现 | 随时重建相同环境 |
| 容易出错 | 代码审查保证质量 |
| 难以协作 | PR 流程管理变更 |
| 环境漂移 | 代码即真实状态 |
| 效率低下 | 自动化批量操作 |

### IaC 工具对比

| 工具 | 语言 | 特点 | 适用场景 |
|------|------|------|----------|
| **Terraform** | HCL | 声明式，跨云，生态丰富 | 云资源编排（首选） |
| Pulumi | Python/JS/Go | 通用编程语言，灵活 | 需要复杂逻辑 |
| CloudFormation | YAML/JSON | AWS 原生，深度集成 | 纯 AWS 环境 |
| Ansible | YAML | 配置管理 + 编排 | 服务器配置 |

**本教程选择 Terraform**：
- 阿里云官方支持（alicloud provider）
- 社区活跃，模块丰富
- 学习曲线平缓，HCL 语法直观
- 跨云能力（未来迁移多云更方便）

---

## 10.2 HCL 语法基础

### HCL 简介

**HashiCorp Configuration Language (HCL)** 是 Terraform 使用的配置语言，设计目标是人类可读、机器可写。

### 基本语法元素

#### Block（块）

Block 是 HCL 的基本组织单元，用 `{}` 包裹：

```hcl
resource "alicloud_instance" "web" {
  instance_type   = "ecs.g6.large"
  image_id        = "ubuntu_22_04_x64_20G_alibase_20230907.vhd"
  instance_name   = "web-server"
}
```

结构：`<BLOCK_TYPE> "<BLOCK_LABEL1>" "<BLOCK_LABEL2>" { ... }`

#### Argument（参数）

Argument 用于给 Block 内的属性赋值：

```hcl
instance_type = "ecs.g6.large"  # 字符串
cpu_core_count = 4              # 数字
auto_renew = true               # 布尔值
```

#### Expression（表达式）

Expression 可以计算值，支持：
- 字面量（字符串、数字、布尔值）
- 变量引用
- 函数调用
- 条件表达式

```hcl
# 字符串插值
instance_name = "web-${var.environment}"

# 条件表达式
instance_type = var.is_production ? "ecs.g6.xlarge" : "ecs.g6.large"

# 函数调用
availability_zones = slice(data.alicloud_zones.default.zones, 0, 2)
```

#### 注释

```hcl
# 单行注释（推荐）

/*
  多行注释
  用于说明复杂配置
*/
```

### 数据类型

```hcl
# 字符串
name = "hello"

# 数字
count = 42
price = 3.14

# 布尔值
enabled = true

# 列表（List）
zones = ["cn-hangzhou-a", "cn-hangzhou-b"]

# 映射（Map）
tags = {
  Environment = "production"
  Team        = "devops"
}
```

---

## 10.3 Provider 概念

### Provider 是什么

**Provider（提供者）** 是 Terraform 与云平台 API 交互的插件。每个云平台（阿里云、AWS、GCP）都有自己的 Provider。

### 配置 alicloud Provider

```hcl
# versions.tf
terraform {
  required_version = ">= 1.0"

  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 1.200"
    }
  }
}

# provider.tf
provider "alicloud" {
  access_key = var.alicloud_access_key
  secret_key = var.alicloud_secret_key
  region     = var.region
}
```

### Provider 认证方式

**方式 1：环境变量（推荐用于 CI/CD）**

```bash
export ALICLOUD_ACCESS_KEY="your-access-key"
export ALICLOUD_SECRET_KEY="your-secret-key"
export ALICLOUD_REGION="cn-hangzhou"
```

**方式 2：变量传入**

```hcl
variable "alicloud_access_key" {
  description = "阿里云 Access Key"
  type        = string
  sensitive   = true
}

variable "alicloud_secret_key" {
  description = "阿里云 Secret Key"
  type        = string
  sensitive   = true
}
```

**方式 3：RAM Role（ECS 上运行 Terraform）**

```hcl
provider "alicloud" {
  region = "cn-hangzhou"
  # 自动从 ECS metadata 获取临时凭证
}
```

### 初始化 Provider

```bash
terraform init

# 输出示例：
# Initializing the backend...
# Initializing provider plugins...
# - Finding aliyun/alicloud versions matching "~> 1.200"...
# - Installing aliyun/alicloud v1.200.0...
# Terraform has been successfully initialized!
```

---

## 10.4 Resource 和 Data Source

### Resource（资源）

**Resource** 是 Terraform 管理的核心对象，代表一个云资源（ECS、VPC、RDS 等）。

```hcl
# 创建 ECS 实例
resource "alicloud_instance" "web" {
  instance_name        = "web-server"
  instance_type        = "ecs.g6.large"
  image_id             = "ubuntu_22_04_x64_20G_alibase_20230907.vhd"
  vswitch_id           = alicloud_vswitch.main.id
  security_groups      = [alicloud_security_group.web.id]
  internet_max_bandwidth_out = 5

  system_disk_category = "cloud_essd"
  system_disk_size     = 40

  tags = {
    Environment = "production"
    Role        = "web"
  }
}
```

**Resource 生命周期**：
1. `terraform plan` - 预览变更
2. `terraform apply` - 创建/更新/删除资源
3. `terraform destroy` - 删除所有资源

### Resource 参数类型

- **Required（必需）**：必须提供，否则报错
- **Optional（可选）**：可以不填，有默认值
- **Computed（计算）**：由 Provider 计算，不能手动指定

```hcl
resource "alicloud_instance" "web" {
  instance_type = "ecs.g6.large"  # Required
  image_id      = "ubuntu..."     # Required
  instance_name = "web"           # Optional（默认空）
  id            = ???             # Computed（自动生成的 ID）
  public_ip     = ???             # Computed（自动分配的 IP）
}
```

### Data Source（数据源）

**Data Source** 用于查询已存在的资源，不创建新资源。

```hcl
# 查询最新的 Ubuntu 镜像
data "alicloud_images" "ubuntu" {
  owners      = "system"
  name_regex  = "^ubuntu_22"
  most_recent = true
}

# 使用查询结果
resource "alicloud_instance" "web" {
  image_id = data.alicloud_images.ubuntu.images[0].id
}

# 查询可用区
data "alicloud_zones" "default" {
  available_resource_creation = "VSwitch"
  available_instance_type     = "ecs.g6.large"
}
```

### Resource vs Data Source

| 特性 | Resource | Data Source |
|------|----------|-------------|
| 作用 | 创建/管理资源 | 查询已有资源 |
| 生命周期 | Terraform 管理 | 只读，不管理 |
| 关键字 | `resource` | `data` |
| 示例 | 创建 ECS | 查询已有 VPC |

---

## 10.5 Variable 和 Output

### Input Variable（输入变量）

用于参数化配置，提高复用性。

```hcl
# variables.tf

variable "region" {
  description = "阿里云地域"
  type        = string
  default     = "cn-hangzhou"
}

variable "instance_count" {
  description = "ECS 实例数量"
  type        = number
  default     = 2
}

variable "tags" {
  description = "资源标签"
  type        = map(string)
  default = {
    Environment = "dev"
    Project     = "demo"
  }
}

variable "availability_zones" {
  description = "可用区列表"
  type        = list(string)
  default     = ["cn-hangzhou-a", "cn-hangzhou-b"]
}

# 对象类型
variable "instance_config" {
  description = "ECS 配置"
  type = object({
    instance_type    = string
    disk_size        = number
    enable_public_ip = bool
  })
  default = {
    instance_type    = "ecs.g6.large"
    disk_size        = 40
    enable_public_ip = true
  }
}
```

### Variable 验证

```hcl
variable "instance_type" {
  description = "ECS 实例规格"
  type        = string

  validation {
    condition     = can(regex("^ecs\\.", var.instance_type))
    error_message = "实例规格必须以 ecs. 开头"
  }
}

variable "environment" {
  description = "环境名称"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "环境必须是 dev、staging 或 prod"
  }
}
```

### 敏感值

```hcl
variable "db_password" {
  description = "数据库密码"
  type        = string
  sensitive   = true  # 标记为敏感，不会在输出中显示
}
```

### Variable 优先级

变量可以通过多种方式赋值，优先级从高到低：

1. `-var` 命令行参数
2. `.tfvars` 文件（`terraform.tfvars` 或 `*.auto.tfvars`）
3. 环境变量 `TF_VAR_<name>`
4. `variable` 的 `default` 值

```bash
# 方式 1：命令行
terraform apply -var="region=cn-beijing"

# 方式 2：terraform.tfvars 文件
# region = "cn-hangzhou"
# instance_count = 3

# 方式 3：环境变量
export TF_VAR_region="cn-hangzhou"
```

### Output（输出值）

用于暴露模块的输出信息。

```hcl
# outputs.tf

output "instance_id" {
  description = "ECS 实例 ID"
  value       = alicloud_instance.web.id
}

output "public_ip" {
  description = "ECS 公网 IP"
  value       = alicloud_instance.web.public_ip
}

output "instance_ips" {
  description = "所有实例 IP"
  value       = alicloud_instance.web[*].public_ip
}

# 敏感输出
output "db_connection" {
  description = "数据库连接字符串"
  value       = "mysql://${alicloud_db_instance.main.connection_string}:3306"
  sensitive   = true
}
```

### 查看输出

```bash
terraform output              # 查看所有输出
terraform output public_ip    # 查看特定输出
terraform output -json db_connection  # 查看敏感输出
```

---

## 10.6 Module 设计

### 什么是 Module

**Module（模块）** 是 Terraform 的组织单元，一个目录就是一个模块。模块可以复用、共享、版本化。

### 模块类型

- **Root Module（根模块）**：当前工作目录，包含 `main.tf`
- **Child Module（子模块）**：被根模块调用的模块
- **Public Module（公共模块）**：Terraform Registry 上的模块

### 目录结构示例

```
terraform-project/
├── main.tf              # 根模块
├── variables.tf
├── outputs.tf
├── terraform.tfvars
│
├── modules/             # 子模块目录
│   ├── vpc/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── ecs/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── rds/
│       ├── main.tf
│       ├── variables.tf
│       └── outputs.tf
```

### 调用子模块

```hcl
# main.tf（根模块）

module "vpc" {
  source = "./modules/vpc"

  vpc_cidr    = "10.0.0.0/8"
  environment = var.environment
}

module "ecs" {
  source = "./modules/ecs"

  vswitch_id     = module.vpc.vswitch_id
  instance_type  = "ecs.g6.large"
  instance_count = 2
}

module "rds" {
  source = "./modules/rds"

  vswitch_id  = module.vpc.vswitch_id
  db_password = var.db_password
}
```

### 子模块示例

```hcl
# modules/vpc/main.tf

variable "vpc_cidr" {
  type = string
}

variable "environment" {
  type = string
}

resource "alicloud_vpc" "main" {
  vpc_name   = "${var.environment}-vpc"
  cidr_block = var.vpc_cidr
}

resource "alicloud_vswitch" "main" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = cidrsubnet(var.vpc_cidr, 8, 1)
  zone_id      = "cn-hangzhou-a"
  vswitch_name = "${var.environment}-vswitch"
}

output "vpc_id" {
  value = alicloud_vpc.main.id
}

output "vswitch_id" {
  value = alicloud_vswitch.main.id
}
```

### 模块源

```hcl
# 本地目录
module "vpc" {
  source = "./modules/vpc"
}

# Git 仓库
module "vpc" {
  source  = "git::https://github.com/example/terraform-modules.git//vpc"
  version = "v1.0.0"
}

# Terraform Registry
module "vpc" {
  source  = "terraform-alicloud-modules/vpc/alicloud"
  version = "1.0.0"
}
```

---

## 10.7 State 管理

### 什么是 State

**State（状态）** 是 Terraform 记录的基础设施元数据，存储在 `terraform.tfstate` 文件中。
State 将 Terraform 配置映射到真实资源。

### 本地 State

默认情况下，State 存储在本地：

```bash
terraform apply
# 生成 terraform.tfstate
```

**本地 State 的问题**：
- 不适合团队协作（不能提交到 Git）
- 没有锁机制，多人操作会冲突
- 敏感信息（密码、密钥）明文存储

### 远程 State（OSS）

使用阿里云 OSS 存储远程 State：

```hcl
# backend.tf
terraform {
  backend "oss" {
    bucket         = "terraform-state-prod"
    key            = "prod/terraform.tfstate"
    region         = "cn-hangzhou"
    encrypt        = true
    tablestore_endpoint = "https://tf-state-lock.cn-hangzhou.ots.aliyuncs.com"
    tablestore_table  = "terraform-lock"
  }
}
```

**配置步骤**：

```bash
# 1. 创建 OSS Bucket
aliyun oss mb oss://terraform-state-prod --region cn-hangzhou

# 2. 开启版本控制（防止误删）
aliyun oss bucket-versioning --region cn-hangzhou put terraform-state-prod enable

# 3. 创建 TableStore 表（State Locking）
# 在阿里云控制台创建 TableStore 实例和表

# 4. 初始化后端
terraform init
```

### State Locking（状态锁）

远程 State 支持锁机制，防止并发操作：

```bash
# 操作 1：terraform apply（获得锁）
# 操作 2：terraform apply（等待锁释放）
# Error: Error acquiring the state lock
# Lock Info:
#   ID:        xxx
#   Path:      terraform-state-prod/prod/terraform.tfstate
#   Operation: OperationTypeApply
```

### State 操作

```bash
terraform state list                          # 查看 State
terraform state show alicloud_instance.web    # 查看特定资源
terraform state mv 'old.name' 'new.name'      # 移动资源
terraform state rm alicloud_instance.web      # 从 State 移除（不删除真实资源）
terraform force-unlock <LOCK_ID>              # 强制解锁
```

### State 安全

- **不要提交到 Git**：`terraform.tfstate` 包含敏感信息
- **启用版本控制**：OSS 开启版本控制，可以回滚
- **启用加密**：OSS 服务端加密
- **限制访问**：RAM 策略控制 State 访问权限

---

## 10.8 Workspace 与环境隔离

### Workspace 概念

**Workspace** 允许同一份代码管理多个环境（dev/staging/prod），每个 Workspace 有独立的 State。

### 使用 Workspace

```bash
terraform workspace new dev       # 创建
terraform workspace new staging
terraform workspace new prod

terraform workspace select dev    # 切换
terraform workspace show          # 查看当前
terraform workspace list          # 列出所有
```

### 在配置中使用 Workspace

```hcl
locals {
  instance_type = {
    dev     = "ecs.g6.large"
    staging = "ecs.g6.xlarge"
    prod    = "ecs.g6.2xlarge"
  }

  instance_count = {
    dev     = 1
    staging = 2
    prod    = 3
  }
}

resource "alicloud_instance" "web" {
  instance_type = local.instance_type[terraform.workspace]
  count         = local.instance_count[terraform.workspace]

  tags = {
    Environment = terraform.workspace
  }
}
```

### Workspace 目录结构

```
terraform-project/
├── main.tf
├── variables.tf
├── outputs.tf
├── backend.tf          # 远程 State 配置
├── terraform.tfvars    # 公共变量
├── dev.tfvars          # dev 环境变量
├── staging.tfvars      # staging 环境变量
└── prod.tfvars         # prod 环境变量
```

```bash
# 部署不同环境
terraform workspace select dev
terraform apply -var-file="dev.tfvars"

terraform workspace select staging
terraform apply -var-file="staging.tfvars"

terraform workspace select prod
terraform apply -var-file="prod.tfvars"
```

---

## 10.9 Terraform import

### Import 场景

**Import** 用于将已存在的云资源导入 Terraform State，开始用代码管理。

### Import 步骤

**步骤 1：编写 Resource 配置**

```hcl
resource "alicloud_instance" "existing" {
  # 先留空，import 后填充
}
```

**步骤 2：执行 Import**

```bash
terraform import alicloud_instance.existing i-bp1xxxxxxxxxxxxx
# Import prepared!
```

**步骤 3：查看 State 并更新配置**

```bash
terraform state show alicloud_instance.existing
# 将 State 中的属性复制到 main.tf
```

**步骤 4：验证**

```bash
terraform plan
# 应该显示 No changes，表示配置与真实资源一致
```

---

## 10.10 最佳实践

### 命名规范

```hcl
# 资源命名：小写 + 下划线
resource "alicloud_instance" "web_server" { }

# 变量命名：小写 + 下划线
variable "instance_type" { }

# 标签命名：大驼峰
tags = {
  Environment = "production"
  Team        = "devops"
}
```

### 目录结构

```
terraform-project/
├── README.md
├── .gitignore
├── versions.tf           # Provider 版本
├── provider.tf           # Provider 配置
├── backend.tf            # 远程 State
├── variables.tf          # 输入变量
├── outputs.tf            # 输出
├── main.tf               # 主配置
├── terraform.tfvars      # 变量值（不提交到 Git）
├── modules/              # 子模块
│   ├── vpc/
│   ├── ecs/
│   └── rds/
└── environments/         # 环境配置
    ├── dev/
    ├── staging/
    └── prod/
```

### .gitignore

```gitignore
*.tfstate
*.tfstate.*
.terraform/
.terraform.lock.hcl
crash.log
override.tf
override.tf.json
*_override.tf
*_override.tf.json
*.tfvars
!terraform.tfvars.example
```

### 其他最佳实践

1. **锁定 Provider 版本**：使用 `required_providers` 指定版本
2. **使用远程 State**：团队协作必须
3. **变量描述**：所有变量都要有 `description`
4. **标签规范**：所有资源打标签（Environment、Team、Project）
5. **模块化**：复用逻辑封装成模块
6. **Code Review**：所有变更通过 PR 审查
7. **CI/CD 集成**：自动运行 `terraform plan`
8. **定期备份 State**：OSS 开启版本控制

---

## 实验

### Lab 1: 用 Terraform 从零搭建 VPC + ECS + 安全组

**目标**：使用 Terraform 创建完整的网络环境和 ECS 实例

**项目结构**：

```bash
mkdir terraform-lab && cd terraform-lab
touch main.tf variables.tf outputs.tf versions.tf provider.tf
```

**versions.tf**：

```hcl
terraform {
  required_version = ">= 1.0"
  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 1.200"
    }
  }
}
```

**variables.tf**：

```hcl
variable "region" {
  description = "阿里云地域"
  type        = string
  default     = "cn-hangzhou"
}

variable "environment" {
  description = "环境名称"
  type        = string
  default     = "dev"
}

variable "instance_type" {
  description = "ECS 实例规格"
  type        = string
  default     = "ecs.g6.large"
}

variable "instance_count" {
  description = "ECS 数量"
  type        = number
  default     = 2
}
```

**main.tf**：

```hcl
# VPC
resource "alicloud_vpc" "main" {
  vpc_name   = "${var.environment}-vpc"
  cidr_block = "10.0.0.0/8"
}

# VSwitch
resource "alicloud_vswitch" "main" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.1.0.0/16"
  zone_id      = "cn-hangzhou-a"
  vswitch_name = "${var.environment}-vswitch"
}

# 安全组
resource "alicloud_security_group" "web" {
  name        = "${var.environment}-web-sg"
  vpc_id      = alicloud_vpc.main.id
  description = "Web server security group"
}

resource "alicloud_security_group_rule" "ssh" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "22/22"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  priority          = 1
}

resource "alicloud_security_group_rule" "http" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "80/80"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  priority          = 1
}

# 查询最新 Ubuntu 镜像
data "alicloud_images" "ubuntu" {
  owners      = "system"
  name_regex  = "^ubuntu_22"
  most_recent = true
}

# ECS 实例
resource "alicloud_instance" "web" {
  count = var.instance_count

  instance_name   = "${var.environment}-web-${count.index}"
  instance_type   = var.instance_type
  image_id        = data.alicloud_images.ubuntu.images[0].id
  vswitch_id      = alicloud_vswitch.main.id
  security_groups = [alicloud_security_group.web.id]

  system_disk_category = "cloud_essd"
  system_disk_size     = 40
  internet_max_bandwidth_out = 5

  tags = {
    Environment = var.environment
    Role        = "web"
  }
}
```

**outputs.tf**：

```hcl
output "vpc_id" {
  description = "VPC ID"
  value       = alicloud_vpc.main.id
}

output "instance_ids" {
  description = "ECS 实例 ID 列表"
  value       = alicloud_instance.web[*].id
}

output "public_ips" {
  description = "ECS 公网 IP 列表"
  value       = alicloud_instance.web[*].public_ip
}
```

**执行部署**：

```bash
terraform init
terraform plan
terraform apply
terraform output public_ips
terraform destroy  # 测试完成后
```

详见 [labs/01-vpc-ecs.md](labs/01-vpc-ecs.md)

### Cloud-lab: 配置远程 State 存 OSS，用 Workspace 管理多环境

**目标**：配置远程 State 存储，使用 Workspace 管理 dev/staging/prod 环境

**步骤**：

1. **创建 OSS Bucket**

```bash
aliyun oss mb oss://terraform-state-$(date +%s) --region cn-hangzhou
aliyun oss bucket-versioning --region cn-hangzhou put terraform-state-xxx enable
```

2. **配置远程 State**

```hcl
# backend.tf
terraform {
  backend "oss" {
    bucket  = "terraform-state-xxx"
    key     = "terraform.tfstate"
    region  = "cn-hangzhou"
    encrypt = true
  }
}
```

3. **创建 Workspace 并部署**

```bash
terraform workspace new dev
terraform workspace new staging
terraform workspace new prod

# 部署 dev
terraform workspace select dev
terraform apply -var-file="dev.tfvars"

# 部署 prod
terraform workspace select prod
terraform apply -var-file="prod.tfvars"
```

详见 [cloud-lab/remote-state.md](cloud-lab/remote-state.md)

---

## 总结

本模块学习了 Terraform IaC 的核心概念和实践：

- **IaC 优势**：版本控制、可重复、自动化、协作
- **HCL 语法**：Block、Argument、Expression
- **Provider**：与阿里云 API 交互
- **Resource & Data Source**：创建资源 vs 查询资源
- **Variable & Output**：参数化配置
- **Module**：复用和组织代码
- **State**：远程存储、锁机制
- **Workspace**：多环境管理
- **Import**：导入已有资源
- **最佳实践**：命名、目录结构、安全

完成本模块后，你应该能够：
- 使用 Terraform 管理阿里云资源
- 设计可复用的模块
- 配置远程 State 和团队协作
- 使用 Workspace 管理多环境

---

## 下一步

- 自测清单 -> [checkpoint.md](checkpoint.md)
- 下一模块 -> [Module 11: Ansible 配置管理](../11-ansible/)
