# Cloud Lab：远程 State 管理

> 预计时间：60 分钟

## 实验目标

在本实验中，你将学习：

- 创建 OSS Bucket 用于存储 Terraform 远程 State
- 开启 OSS Bucket 版本控制，防止 State 被误删
- 配置 Terraform OSS Backend，将本地 State 迁移到远程
- 创建 TableStore 实例和数据表，实现 State Locking
- 使用 Workspace 管理 dev / staging / prod 多环境
- 理解远程 State 在团队协作中的重要性

---

## 前置条件

1. **完成 Lab 01**：已掌握 Terraform 基本操作（init / plan / apply / destroy）
2. **阿里云账号**：需要以下权限：
   - `AliyunOSSFullAccess`（OSS 操作）
   - `AliyunOTSFullAccess`（TableStore 操作）
   - `AliyunVPCFullAccess` + `AliyunECSFullAccess`（创建实验资源）
3. **aliyun CLI**：已安装并配置好 AccessKey（[安装指南](https://help.aliyun.com/document_detail/139508.html)）
4. **Terraform** >= 1.0

验证 CLI：

```bash
aliyun version
terraform version
```

---

## 详细步骤

### 步骤 1：创建 OSS Bucket

OSS Bucket 用于存储 Terraform State 文件。

```bash
# 生成唯一 Bucket 名称（避免全局冲突）
BUCKET_NAME="terraform-state-$(date +%s)"
echo "Bucket 名称: ${BUCKET_NAME}"

# 创建 Bucket
aliyun oss mb oss://${BUCKET_NAME} --region cn-hangzhou

# 开启版本控制（关键！防止 State 被覆盖或误删）
aliyun oss bucket-versioning --region cn-hangzhou put ${BUCKET_NAME} enable

# 验证版本控制状态
aliyun oss bucket-versioning --region cn-hangzhou get ${BUCKET_NAME}
# 预期输出：Enabled
```

**为什么开启版本控制？**

- 每次 State 更新都会保留历史版本
- 如果 State 被意外损坏，可以回滚到之前的版本
- 相当于 State 的"时光机"

### 步骤 2：创建 TableStore 实例和数据表

TableStore 用于 State Locking，防止多人同时操作导致 State 损坏。

**方式 1：通过阿里云控制台创建**

1. 登录 [TableStore 控制台](https://otsnext.console.aliyun.com/)
2. 创建实例：
   - 实例名称：`tf-state-lock`
   - 实例类型：高性能型
   - 地域：cn-hangzhou
3. 创建数据表：
   - 表名：`terraform-lock`
   - 主键：`LockID`（String 类型）

**方式 2：通过 CLI 创建**

```bash
# 创建 TableStore 实例
aliyun ots InsertInstance \
  --InstanceName tf-state-lock \
  --Description "Terraform state locking"

# 注意：TableStore 数据表需要通过控制台或 SDK 创建
# 进入控制台 -> 选择实例 -> 创建表
# 表名：terraform-lock
# 主键：LockID (String)
```

记录 TableStore 的 Endpoint：

```bash
# Endpoint 格式：https://<实例名>.<地域>.ots.aliyuncs.com
TABLESTORE_ENDPOINT="https://tf-state-lock.cn-hangzhou.ots.aliyuncs.com"
echo "TableStore Endpoint: ${TABLESTORE_ENDPOINT}"
```

### 步骤 3：准备 Terraform 项目

创建一个新的项目目录，复用 Lab 01 的配置并添加 Backend：

```bash
mkdir -p ~/terraform-lab/remote-state && cd ~/terraform-lab/remote-state
```

创建 `versions.tf`：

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

创建 `variables.tf`：

```hcl
# variables.tf
variable "region" {
  description = "阿里云地域"
  type        = string
  default     = "cn-hangzhou"
}

variable "environment" {
  description = "环境标识"
  type        = string
  default     = "dev"
}

variable "instance_type" {
  description = "ECS 实例规格"
  type        = string
  default     = "ecs.g6.large"
}
```

创建 `main.tf`（简化版，仅创建 VPC 用于演示）：

```hcl
# main.tf
provider "alicloud" {
  region = var.region
}

resource "alicloud_vpc" "main" {
  vpc_name   = "${var.environment}-vpc"
  cidr_block = "10.0.0.0/8"

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

resource "alicloud_vswitch" "main" {
  vpc_id       = alicloud_vpc.main.id
  cidr_block   = "10.1.0.0/16"
  zone_id      = "cn-hangzhou-h"
  vswitch_name = "${var.environment}-vswitch"
}
```

创建 `outputs.tf`：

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
```

### 步骤 4：先用本地 State 创建资源

先不配置 Backend，使用默认的本地 State：

```bash
terraform init
terraform plan
terraform apply -var="environment=dev"
```

确认资源创建成功，此时目录中有 `terraform.tfstate` 文件：

```bash
ls -la terraform.tfstate
# -rw-r--r-- 1 klee klee  xxxx terraform.tfstate

# 查看 State 内容
terraform state list
# alicloud_vpc.main
# alicloud_vswitch.main
```

### 步骤 5：配置 OSS Backend

创建 `backend.tf`，将 State 存储切换到 OSS：

```hcl
# backend.tf
terraform {
  backend "oss" {
    bucket              = "terraform-state-xxxxxxxx"  # 替换为你的 Bucket 名称
    key                 = "dev/terraform.tfstate"
    region              = "cn-hangzhou"
    encrypt             = true
    tablestore_endpoint = "https://tf-state-lock.cn-hangzhou.ots.aliyuncs.com"
    tablestore_table    = "terraform-lock"
  }
}
```

> **注意**：将 `bucket` 值替换为你在步骤 1 中创建的实际 Bucket 名称。

### 步骤 6：迁移 State 到 OSS

运行 `terraform init`，Terraform 会检测到 Backend 配置变更并提示迁移：

```bash
terraform init
```

预期输出：

```
Initializing the backend...
Do you want to copy existing state to the new backend?
  Press "yes" to confirm the migration, or "no" to cancel.
  Enter a value: yes

Successfully configured the backend "oss"!
```

输入 `yes` 后，Terraform 会：

1. 将本地 `terraform.tfstate` 上传到 OSS
2. 删除本地的 `terraform.tfstate` 文件

验证迁移成功：

```bash
# 本地 State 文件应该已删除
ls terraform.tfstate
# ls: cannot access 'terraform.tfstate': No such file or directory

# State 应该可以从远程获取
terraform state list
# alicloud_vpc.main
# alicloud_vswitch.main

# 在 OSS 中查看 State 文件
aliyun oss ls oss://${BUCKET_NAME}/dev/
# 应该看到 terraform.tfstate
```

### 步骤 7：配置 Workspace 管理多环境

创建三个 Workspace 对应不同环境：

```bash
# 创建 Workspace
terraform workspace new dev
terraform workspace new staging
terraform workspace new prod

# 查看当前 Workspace
terraform workspace show
# default

# 列出所有 Workspace
terraform workspace list
#   default
# * dev         <-- 当前选中（带 * 号）
#   staging
#   prod
```

修改 `backend.tf`，让每个 Workspace 使用不同的 State 路径：

```hcl
# backend.tf
terraform {
  backend "oss" {
    bucket              = "terraform-state-xxxxxxxx"  # 替换为实际名称
    key                 = "terraform.tfstate"          # Workspace 会自动作为前缀
    region              = "cn-hangzhou"
    encrypt             = true
    tablestore_endpoint = "https://tf-state-lock.cn-hangzhou.ots.aliyuncs.com"
    tablestore_table    = "terraform-lock"
  }
}
```

> 使用 Workspace 后，Terraform 会自动将 State 存储在 `env:/<workspace_name>/terraform.tfstate` 路径下。

### 步骤 8：为不同环境部署资源

```bash
# 切换到 dev 环境
terraform workspace select dev
terraform apply -var="environment=dev" -var="instance_type=ecs.g6.large"

# 切换到 staging 环境
terraform workspace select staging
terraform apply -var="environment=staging" -var="instance_type=ecs.g6.large"

# 切换到 prod 环境
terraform workspace select prod
terraform apply -var="environment=prod" -var="instance_type=ecs.g6.xlarge"
```

验证 OSS 中的 State 文件结构：

```bash
aliyun oss ls oss://${BUCKET_NAME}/ --recursive
# env:/dev/terraform.tfstate
# env:/staging/terraform.tfstate
# env:/prod/terraform.tfstate
```

### 步骤 9：验证 State Locking

打开两个终端窗口，模拟并发操作：

**终端 1**：执行一个长时间操作

```bash
terraform workspace select dev
terraform apply -var="environment=dev"
# 此时会持有 State Lock
```

**终端 2**：尝试同时操作

```bash
terraform workspace select dev
terraform plan
```

终端 2 会收到锁冲突错误：

```
Error: Error acquiring the state lock

Lock Info:
  ID:        xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
  Path:      terraform-state-xxx/env:/dev/terraform.tfstate
  Operation: OperationTypePlan
  Who:       klee@workstation
  Created:   2024-01-15 10:30:00 +0000 UTC

Terraform has already acquired a state lock. Another process is
modifying the state...
```

这就是 State Locking 的作用 —— 防止并发操作导致 State 损坏。

### 步骤 10：使用 tfvars 文件管理环境变量

创建各环境的变量文件：

```hcl
# dev.tfvars
environment   = "dev"
instance_type = "ecs.g6.large"
```

```hcl
# staging.tfvars
environment   = "staging"
instance_type = "ecs.g6.large"
```

```hcl
# prod.tfvars
environment   = "prod"
instance_type = "ecs.g6.xlarge"
```

使用 tfvars 部署：

```bash
terraform workspace select dev
terraform apply -var-file="dev.tfvars"

terraform workspace select prod
terraform apply -var-file="prod.tfvars"
```

### 步骤 11：查看远程 State 版本

由于开启了 OSS 版本控制，可以查看 State 的历史版本：

```bash
# 列出 State 文件的所有版本
aliyun oss ls oss://${BUCKET_NAME}/env:/dev/ --all-type
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] OSS Bucket 已创建，版本控制已开启
- [ ] TableStore 实例和数据表已创建
- [ ] `terraform init` 成功配置 OSS Backend
- [ ] 本地 State 已迁移到 OSS，本地 `terraform.tfstate` 已删除
- [ ] `terraform state list` 可以从远程获取 State
- [ ] 三个 Workspace（dev / staging / prod）已创建
- [ ] 每个 Workspace 有独立的 State
- [ ] State Locking 正常工作（并发操作被阻止）
- [ ] OSS 中可以看到各 Workspace 的 State 文件

---

## 思考题

1. **为什么需要远程 State？** 本地 State 在团队协作中有哪些问题？远程 State 如何解决这些问题？

2. **State Locking 的必要性**：如果没有 State Locking，两个人同时执行 `terraform apply` 会发生什么？TableStore 是如何实现分布式锁的？

3. **版本控制的价值**：假设 State 文件被意外损坏（比如手动编辑了 JSON），如何利用 OSS 版本控制恢复？

4. **Workspace vs 目录隔离**：除了 Workspace，另一种多环境管理方式是为每个环境创建独立目录（如 `environments/dev/`、`environments/prod/`）。各自的优缺点是什么？

5. **安全考量**：远程 State 中可能包含密码、密钥等敏感信息。除了 OSS 加密，还有哪些措施可以保护 State 安全？（提示：RAM 策略、KMS 加密、网络隔离）

---

## 清理步骤

```bash
# 1. 销毁所有 Workspace 中的资源
for ws in dev staging prod; do
  terraform workspace select $ws
  terraform destroy -auto-approve -var="environment=$ws"
done

# 2. 切回 default Workspace 并删除其他 Workspace
terraform workspace select default
terraform workspace delete dev
terraform workspace delete staging
terraform workspace delete prod

# 3. 销毁 default Workspace 中的资源（如果有）
terraform destroy -auto-approve -var="environment=dev" || true

# 4. 删除 OSS 中的 State 文件
aliyun oss rm oss://${BUCKET_NAME}/ --recursive --force

# 5. 删除 OSS Bucket（需要先清空）
aliyun oss rm oss://${BUCKET_NAME} --all-type --recursive --force
aliyun oss rm oss://${BUCKET_NAME} -b

# 6. 删除 TableStore 实例（需要在控制台操作）
# 登录 TableStore 控制台 -> 选择实例 -> 删除

# 7. 清理本地文件
cd ~
rm -rf ~/terraform-lab/remote-state

# 8. 最终验证：登录阿里云控制台确认所有资源已清理
```
