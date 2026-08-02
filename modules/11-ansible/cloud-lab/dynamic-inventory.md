# Cloud Lab：动态 Inventory

> 预计时间：45 分钟

## 实验目标

在本实验中，你将学习：

- 配置阿里云动态 Inventory 插件，自动发现 ECS 实例
- 为 ECS 实例打标签（Tag），实现逻辑分组
- 编写 Playbook 通过标签和目标组选择特定实例
- 理解动态 Inventory 相比静态 Inventory 的优势
- 在 CI/CD 场景中使用动态 Inventory 自动化运维

---

## 前置条件

1. **已有 ECS 实例**：至少 2 台运行中的 ECS 实例（可通过 Lab 01 的 Terraform 创建）
2. **Ansible** >= 2.14 已安装
3. **阿里云 CLI**：已安装并配置 AccessKey
4. **RAM 权限**：AccessKey 对应的 RAM 用户需要 `AliyunECSReadOnlyAccess` 权限
5. **alibaba.alicloud Collection**：需要安装 Ansible 的阿里云 Collection

安装 Collection：

```bash
ansible-galaxy collection install alibaba.alicloud

# 验证安装
ansible-galaxy collection list | grep alicloud
```

设置环境变量：

```bash
export ALICLOUD_ACCESS_KEY="your-access-key-id"
export ALICLOUD_SECRET_KEY="your-secret-key-secret"
export ALICLOUD_REGION="cn-hangzhou"
```

---

## 详细步骤

### 步骤 1：为 ECS 实例打标签

标签是动态 Inventory 分组的基础。通过标签可以将 ECS 按角色、环境等维度分类。

```bash
# 查看当前 ECS 实例
aliyun ecs DescribeInstances --RegionId cn-hangzhou \
  --Status Running \
  --output cols=InstanceId,InstanceName,PublicIpAddress rows=Instances.Instance[]

# 为实例打标签（替换为你的实例 ID）
# Web 服务器标签
aliyun ecs TagResources --RegionId cn-hangzhou \
  --ResourceId.1 i-bp1xxxxxxxxxxxxx \
  --Tag.1.Key Role --Tag.1.Value web \
  --Tag.2.Key Environment --Tag.2.Value production

# 如果有第二台实例，打不同标签
aliyun ecs TagResources --RegionId cn-hangzhou \
  --ResourceId.1 i-bp1yyyyyyyyyyyyy \
  --Tag.1.Key Role --Tag.1.Value db \
  --Tag.2.Key Environment --Tag.2.Value production

# 验证标签
aliyun ecs DescribeTags --RegionId cn-hangzhou \
  --Tag.1.Key Role --Tag.1.Value web
```

### 步骤 2：创建动态 Inventory 配置文件

```bash
mkdir -p ~/ansible-lab/inventory
```

```yaml
# inventory/alicloud.yml
# 阿里云动态 Inventory 插件配置
plugin: alibaba.alicloud.ecs

# 指定要查询的地域
regions:
  - cn-hangzhou

# 只获取运行中的实例
filters:
  status: Running

# 按标签创建主机组
keyed_groups:
  # 按 Role 标签分组 -> tag_Role_web, tag_Role_db
  - prefix: tag
    key: tags

  # 按 Environment 标签分组 -> tag_Environment_production
  - prefix: tag
    key: tags

  # 按地域分组 -> region_cn_hangzhou
  - prefix: region
    key: region_id

  # 按实例规格分组
  - prefix: type
    key: instance_type

# 设置 ansible_host 为公网 IP
compose:
  ansible_host: public_ip_address

# 使用公网 IP 连接
strict: false
```

### 步骤 3：测试动态 Inventory

```bash
# 列出所有主机和组
ansible-inventory -i inventory/alicloud.yml --list

# 以图形方式显示组结构
ansible-inventory -i inventory/alicloud.yml --graph

# 预期输出类似：
# @all:
#   |--@tag_Role_web:
#   |  |--i-bp1xxxxxxxxxxxxx
#   |--@tag_Role_db:
#   |  |--i-bp1yyyyyyyyyyyyy
#   |--@tag_Environment_production:
#   |  |--i-bp1xxxxxxxxxxxxx
#   |  |--i-bp1yyyyyyyyyyyyy
#   |--@region_cn_hangzhou:
#   |  |--i-bp1xxxxxxxxxxxxx
#   |  |--i-bp1yyyyyyyyyyyyy
```

查看特定主机的变量：

```bash
ansible-inventory -i inventory/alicloud.yml --host i-bp1xxxxxxxxxxxxx

# 可以看到实例的详细信息：
# {
#   "ansible_host": "47.xxx.xxx.xxx",
#   "instance_id": "i-bp1xxxxxxxxxxxxx",
#   "instance_type": "ecs.g6.large",
#   "region_id": "cn-hangzhou",
#   "tags": {"Role": "web", "Environment": "production"},
#   ...
# }
```

### 步骤 4：配置 SSH 连接参数

动态 Inventory 获取的实例需要配置 SSH 连接参数。创建 `group_vars` 目录：

```bash
mkdir -p group_vars
```

```yaml
# group_vars/all.yml
---
# 所有主机的通用配置
ansible_user: root
ansible_ssh_private_key_file: ~/.ssh/id_rsa
ansible_python_interpreter: /usr/bin/python3
```

```yaml
# group_vars/tag_Role_web.yml
---
# Web 服务器专用变量
nginx_port: 80
app_port: 8080
```

```yaml
# group_vars/tag_Role_db.yml
---
# 数据库服务器专用变量
db_port: 3306
```

### 步骤 5：编写按标签分组的 Playbook

```yaml
# site.yml
---
# Play 1：配置所有 Web 服务器
- name: 配置 Web 服务器
  hosts: tag_Role_web
  become: yes
  gather_facts: yes

  tasks:
    - name: 显示目标主机信息
      debug:
        msg: "配置 Web 服务器: {{ inventory_hostname }} ({{ ansible_host }})"

    - name: 安装 Nginx
      apt:
        name: nginx
        state: present
        update_cache: yes

    - name: 启动 Nginx
      service:
        name: nginx
        state: started
        enabled: yes

    - name: 部署自定义首页
      copy:
        content: |
          <html>
          <body>
            <h1>Web Server: {{ inventory_hostname }}</h1>
            <p>Environment: production</p>
            <p>IP: {{ ansible_host }}</p>
          </body>
          </html>
        dest: /var/www/html/index.html
      notify: 重载 Nginx

  handlers:
    - name: 重载 Nginx
      service:
        name: nginx
        state: reloaded

# Play 2：配置所有数据库服务器
- name: 配置数据库服务器
  hosts: tag_Role_db
  become: yes
  gather_facts: yes

  tasks:
    - name: 显示目标主机信息
      debug:
        msg: "配置 DB 服务器: {{ inventory_hostname }} ({{ ansible_host }})"

    - name: 安装 PostgreSQL
      apt:
        name:
          - postgresql
          - postgresql-client
        state: present
        update_cache: yes

    - name: 启动 PostgreSQL
      service:
        name: postgresql
        state: started
        enabled: yes

# Play 3：对所有生产环境实例执行通用配置
- name: 通用配置（所有生产实例）
  hosts: tag_Environment_production
  become: yes

  tasks:
    - name: 更新系统包
      apt:
        upgrade: dist
        update_cache: yes

    - name: 配置 NTP 时间同步
      apt:
        name: chrony
        state: present

    - name: 启动 chrony
      service:
        name: chrony
        state: started
        enabled: yes

    - name: 收集系统信息
      setup:
        filter: ansible_distribution*

    - name: 显示系统信息
      debug:
        msg: >
          {{ inventory_hostname }}:
          {{ ansible_facts['distribution'] }} {{ ansible_facts['distribution_version'] }}
```

### 步骤 6：执行 Playbook

```bash
# 语法检查
ansible-playbook site.yml -i inventory/alicloud.yml --syntax-check

# 预览变更
ansible-playbook site.yml -i inventory/alicloud.yml --check

# 只执行 Web 服务器配置
ansible-playbook site.yml -i inventory/alicloud.yml \
  --limit tag_Role_web -v

# 执行全部
ansible-playbook site.yml -i inventory/alicloud.yml -v
```

### 步骤 7：使用 --limit 精确控制

```bash
# 只对特定实例执行
ansible-playbook site.yml -i inventory/alicloud.yml \
  --limit i-bp1xxxxxxxxxxxxx

# 对特定地域的实例执行
ansible-playbook site.yml -i inventory/alicloud.yml \
  --limit region_cn_hangzhou

# 组合多个条件
ansible-playbook site.yml -i inventory/alicloud.yml \
  --limit "tag_Role_web:&tag_Environment_production"
```

### 步骤 8：动态 Inventory + Terraform 联动

实际工作流中，Terraform 创建资源后自动更新 Inventory：

```bash
# 1. Terraform 创建 ECS 并打标签
terraform apply

# 2. 动态 Inventory 自动发现新实例
ansible-inventory -i inventory/alicloud.yml --graph

# 3. Ansible 自动配置新实例
ansible-playbook site.yml -i inventory/alicloud.yml
```

这种联动实现了完全自动化的基础设施管理：
- Terraform 负责"创建什么"（基础设施）
- Ansible 负责"配置什么"（软件和环境）
- 标签是两者之间的桥梁

---

## 验证方法

完成实验后，检查以下项目：

- [ ] `alibaba.alicloud` Collection 已安装
- [ ] ECS 实例已打上 Role 和 Environment 标签
- [ ] `ansible-inventory --graph` 正确显示按标签分组的结构
- [ ] `ansible-inventory --host` 显示实例的详细变量
- [ ] Playbook 通过标签正确选择目标实例
- [ ] Web 服务器 Play 成功安装并启动 Nginx
- [ ] 数据库服务器 Play 成功安装并启动 PostgreSQL
- [ ] 通用配置 Play 对所有生产实例执行

---

## 思考题

1. **动态 vs 静态**：在什么场景下动态 Inventory 比静态 Inventory 更合适？反过来呢？能否两者结合使用？

2. **标签设计**：除了 Role 和 Environment，你还会为 ECS 实例打哪些标签？设计一套完整的标签规范需要考虑哪些因素？

3. **安全性**：动态 Inventory 需要 AccessKey，如何在 CI/CD 环境中安全管理这些凭证？（提示：RAM Role、Vault、OIDC）

4. **性能**：如果有数百台 ECS 实例，动态 Inventory 的查询性能会如何？有哪些优化手段？（提示：`filters`、缓存、多地域拆分）

5. **Terraform + Ansible**：在 Terraform 中可以通过 `local-exec` provisioner 直接调用 Ansible。这种方式与分开执行相比有什么优缺点？

---

## 清理步骤

```bash
# 1. 如果使用 Terraform 创建的 ECS，直接销毁
cd ~/terraform-lab/vpc-ecs
terraform destroy -auto-approve

# 2. 如果手动创建的 ECS，移除标签
aliyun ecs UntagResources --RegionId cn-hangzhou \
  --ResourceId.1 i-bp1xxxxxxxxxxxxx \
  --TagKey.1 Role --TagKey.2 Environment

# 3. 清理本地项目
cd ~
rm -rf ~/ansible-lab

# 4. 清除环境变量
unset ALICLOUD_ACCESS_KEY
unset ALICLOUD_SECRET_KEY
unset ALICLOUD_REGION
```
