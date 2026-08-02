# Module 11: Ansible 配置管理

> 预计学习时间：5 天

## 目录

- [11.1 Ansible 架构](#111-ansible-架构)
- [11.2 Inventory 管理](#112-inventory-管理)
- [11.3 Ad-hoc 命令](#113-ad-hoc-命令)
- [11.4 Playbook 编写](#114-playbook-编写)
- [11.5 Role 设计](#115-role-设计)
- [11.6 Template（Jinja2 模板）](#116-templatejinja2-模板)
- [11.7 阿里云集成](#117-阿里云集成)
- [实验](#实验)

---

## 11.1 Ansible 架构

### 什么是 Ansible

**Ansible** 是一个开源的 IT 自动化引擎，用于配置管理、应用部署、编排等任务。
与 Terraform 管理云资源不同，Ansible 主要管理**服务器上的软件和配置**。

### 核心架构

```
┌─────────────────────────────────────────────────┐
│                 Control Node                     │
│              （Ansible 控制节点）                  │
│                                                  │
│  ┌──────────┐  ┌──────────┐  ┌──────────────┐  │
│  │ Inventory │  │ Playbook │  │   Modules    │  │
│  │ (主机清单) │  │ (剧本)   │  │  (功能模块)   │  │
│  └──────────┘  └──────────┘  └──────────────┘  │
└─────────────────────────────────────────────────┘
          │              │              │
          │    SSH (无代理) │    SSH       │
          v              v              v
   ┌──────────┐   ┌──────────┐   ┌──────────┐
   │Managed   │   │Managed   │   │Managed   │
   │Node 1    │   │Node 2    │   │Node 3    │
   │(被管节点) │   │(被管节点) │   │(被管节点) │
   └──────────┘   └──────────┘   └──────────┘
```

**关键概念**：

- **Control Node（控制节点）**：运行 Ansible 的机器，执行 Playbook
- **Managed Node（被管节点）**：被管理的目标服务器
- **Inventory（主机清单）**：定义被管节点的列表
- **Module（模块）**：Ansible 执行具体任务的插件（如 `apt`、`copy`、`service`）
- **Playbook（剧本）**：YAML 格式的自动化任务定义
- **无代理（Agentless）**：不需要在被管节点安装软件，通过 SSH 连接

### Ansible vs Terraform

| 特性 | Ansible | Terraform |
|------|---------|-----------|
| 主要用途 | 配置管理、应用部署 | 基础设施编排 |
| 范式 | 过程式（逐步执行） | 声明式（描述目标状态） |
| 连接方式 | SSH | 云 API |
| 幂等性 | 支持（多数模块） | 完全支持 |
| 典型场景 | 安装 Nginx、配置 NTP | 创建 VPC、ECS |

**最佳实践**：Terraform 创建基础设施 -> Ansible 配置服务器

### 安装 Ansible

```bash
# 控制节点安装（Ubuntu）
sudo apt update
sudo apt install -y ansible

# 或使用 pip
pip3 install ansible

# 验证安装
ansible --version
# ansible [core 2.15.0]
```

### SSH 配置

```bash
# 生成 SSH 密钥（如果没有）
ssh-keygen -t ed25519 -C "ansible"

# 复制公钥到所有被管节点
ssh-copy-id root@192.168.1.10
ssh-copy-id root@192.168.1.11

# 测试连接
ansible all -m ping -i inventory.ini
```

---

## 11.2 Inventory 管理

### Inventory 是什么

**Inventory（主机清单）** 定义了 Ansible 可以管理的服务器列表，支持分组、变量设置。

### 静态 Inventory - INI 格式

```ini
# inventory.ini

# Web 服务器组
[webservers]
web1 ansible_host=192.168.1.10 ansible_port=22
web2 ansible_host=192.168.1.11

# 数据库服务器组
[dbservers]
db1 ansible_host=192.168.1.20
db2 ansible_host=192.168.1.21

# 组合所有服务器
[production:children]
webservers
dbservers

# 组变量
[webservers:vars]
http_port=80
nginx_version=1.24

[dbservers:vars]
db_port=3306
```

### 静态 Inventory - YAML 格式

```yaml
# inventory.yml
all:
  children:
    webservers:
      hosts:
        web1:
          ansible_host: 192.168.1.10
          ansible_port: 22
        web2:
          ansible_host: 192.168.1.11
      vars:
        http_port: 80
    dbservers:
      hosts:
        db1:
          ansible_host: 192.168.1.20
        db2:
          ansible_host: 192.168.1.21
      vars:
        db_port: 3306
    production:
      children:
        webservers: {}
        dbservers: {}
```

### 常用连接参数

```ini
# 指定 SSH 用户
web1 ansible_user=ubuntu

# 指定 SSH 密钥
web1 ansible_ssh_private_key_file=~/.ssh/id_rsa

# 指定 Python 路径
web1 ansible_python_interpreter=/usr/bin/python3

# 批量设置
[webservers:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=~/.ssh/id_rsa
ansible_python_interpreter=/usr/bin/python3
```

### 动态 Inventory

对于云环境，主机 IP 经常变化，使用**动态 Inventory** 从 API 自动获取主机列表。
详见 11.7 节阿里云集成。

### 验证 Inventory

```bash
# 列出所有主机
ansible-inventory -i inventory.ini --list

# 以图形方式显示
ansible-inventory -i inventory.ini --graph

# 输出示例：
# @all:
#   |--@production:
#   |  |--@webservers:
#   |  |  |--web1
#   |  |  |--web2
#   |  |--@dbservers:
#   |  |  |--db1
#   |  |  |--db2
```

---

## 11.3 Ad-hoc 命令

### 什么是 Ad-hoc 命令

**Ad-hoc 命令**是 Ansible 的一次性命令，不需要写 Playbook，适合快速执行简单任务。

### 语法

```bash
ansible <pattern> -m <module> -a "<arguments>" -i <inventory>
```

### 常用 Ad-hoc 命令

#### 连通性测试

```bash
ansible all -m ping -i inventory.ini
ansible webservers -m ping -i inventory.ini
```

#### 执行命令

```bash
# 在所有主机上执行命令
ansible all -m shell -a "uptime" -i inventory.ini

# 在特定组执行
ansible webservers -m shell -a "df -h" -i inventory.ini

# 使用 sudo
ansible all -m shell -a "whoami" --become -i inventory.ini
```

#### 文件操作

```bash
# 复制文件到远程
ansible all -m copy -a "src=./app.conf dest=/etc/app.conf owner=root mode=644" -i inventory.ini

# 创建目录
ansible all -m file -a "path=/opt/app state=directory mode=755" -i inventory.ini

# 修改文件权限
ansible all -m file -a "path=/opt/app/config.yml mode=600" -i inventory.ini
```

#### 包管理

```bash
# 安装软件包（Ubuntu）
ansible webservers -m apt -a "name=nginx state=present" --become -i inventory.ini

# 安装特定版本
ansible webservers -m apt -a "name=nginx=1.24.0 state=present" --become -i inventory.ini

# 更新所有包
ansible all -m apt -a "upgrade=dist" --become -i inventory.ini
```

#### 服务管理

```bash
# 启动服务
ansible webservers -m service -a "name=nginx state=started" --become -i inventory.ini

# 重启服务
ansible webservers -m service -a "name=nginx state=restarted" --become -i inventory.ini

# 设置开机启动
ansible webservers -m service -a "name=nginx enabled=yes" --become -i inventory.ini
```

#### 用户管理

```bash
# 创建用户
ansible all -m user -a "name=deploy shell=/bin/bash groups=sudo" --become -i inventory.ini

# 删除用户
ansible all -m user -a "name=deploy state=absent" --become -i inventory.ini
```

---

## 11.4 Playbook 编写

### Playbook 基础

**Playbook** 是 Ansible 的核心，用 YAML 格式定义自动化任务。

```yaml
# nginx.yml - 安装并配置 Nginx
---
- name: 配置 Web 服务器
  hosts: webservers
  become: yes
  vars:
    http_port: 80
    server_name: example.com

  tasks:
    - name: 安装 Nginx
      apt:
        name: nginx
        state: present
        update_cache: yes

    - name: 复制 Nginx 配置
      template:
        src: nginx.conf.j2
        dest: /etc/nginx/sites-available/default
      notify: 重启 Nginx

    - name: 启动 Nginx
      service:
        name: nginx
        state: started
        enabled: yes

  handlers:
    - name: 重启 Nginx
      service:
        name: nginx
        state: restarted
```

### Tasks（任务）

每个 Task 调用一个 Ansible Module：

```yaml
tasks:
  - name: 安装 Nginx
    apt:
      name: nginx
      state: present

  - name: 检查磁盘空间
    shell: df -h
    register: disk_info    # 将结果保存到变量

  - name: 显示磁盘信息
    debug:
      var: disk_info.stdout
```

### Handlers（处理器）

Handler 只在被 notify 触发时执行，常用于重启服务：

```yaml
tasks:
  - name: 更新配置文件
    template:
      src: app.conf.j2
      dest: /etc/app.conf
    notify: 重启应用

handlers:
  - name: 重启应用
    service:
      name: myapp
      state: restarted
```

### Variables（变量）

```yaml
# 方式 1：Play 内定义
- hosts: webservers
  vars:
    http_port: 80
    app_version: "1.2.3"

  # 方式 2：变量文件
  vars_files:
    - vars/common.yml
    - vars/{{ environment }}.yml

  tasks:
    - name: 显示变量
      debug:
        msg: "端口: {{ http_port }}, 版本: {{ app_version }}"
```

```yaml
# 方式 3：命令行传入
# ansible-playbook site.yml -e "http_port=8080 environment=prod"

# 方式 4：注册变量（Register）
tasks:
  - name: 获取系统信息
    shell: uname -a
    register: system_info

  - name: 使用注册变量
    debug:
      var: system_info.stdout
```

### 内置变量（Facts）

Ansible 自动收集被管节点的信息：

```yaml
tasks:
  - name: 操作系统
    debug:
      var: ansible_facts['distribution']    # Ubuntu

  - name: IP 地址
    debug:
      var: ansible_facts['default_ipv4']['address']

  - name: CPU 核心数
    debug:
      var: ansible_facts['processor_vcpus']

  - name: 内存大小
    debug:
      var: ansible_facts['memtotal_mb']
```

### Conditionals（条件）

```yaml
tasks:
  # 根据操作系统执行不同任务
  - name: 安装 Apache（CentOS）
    yum:
      name: httpd
      state: present
    when: ansible_facts['distribution'] == "CentOS"

  - name: 安装 Apache（Ubuntu）
    apt:
      name: apache2
      state: present
    when: ansible_facts['distribution'] == "Ubuntu"

  # 根据变量判断
  - name: 安装开发工具
    apt:
      name: "{{ item }}"
      state: present
    loop:
      - vim
      - git
      - htop
    when: environment == "dev"
```

### Loops（循环）

```yaml
tasks:
  # 简单列表循环
  - name: 安装多个软件包
    apt:
      name: "{{ item }}"
      state: present
    loop:
      - nginx
      - python3
      - curl
      - git

  # 字典循环
  - name: 创建多个用户
    user:
      name: "{{ item.name }}"
      shell: "{{ item.shell }}"
      groups: "{{ item.groups }}"
    loop:
      - { name: 'alice', shell: '/bin/bash', groups: 'sudo' }
      - { name: 'bob', shell: '/bin/bash', groups: 'docker' }
```

### 错误处理

```yaml
tasks:
  # 忽略错误
  - name: 尝试启动服务
    service:
      name: myapp
      state: started
    ignore_errors: yes

  # 捕获错误
  - name: 执行可能失败的命令
    shell: /opt/app/check.sh
    register: result
    failed_when: result.rc > 1    # rc > 1 才算失败

  # 重试
  - name: 等待服务就绪
    uri:
      url: http://localhost/health
      status_code: 200
    register: health_result
    until: health_result.status == 200
    retries: 10
    delay: 5
```

### Tags（标签）

```yaml
tasks:
  - name: 安装 Nginx
    apt:
      name: nginx
    tags:
      - nginx
      - install

  - name: 安装监控 Agent
    apt:
      name: prometheus-node-exporter
    tags:
      - monitoring

# 只执行特定标签
# ansible-playbook site.yml --tags "nginx"
# 跳过特定标签
# ansible-playbook site.yml --skip-tags "monitoring"
```

---

## 11.5 Role 设计

### 什么是 Role

**Role（角色）** 是 Ansible 组织 Playbook 的标准方式，将任务、变量、文件、模板按目录结构组织，提高复用性。

### Role 目录结构

```
roles/
└── nginx/
    ├── defaults/        # 默认变量（优先级最低）
    │   └── main.yml
    ├── vars/            # 角色变量（优先级较高）
    │   └── main.yml
    ├── tasks/           # 任务定义
    │   └── main.yml
    ├── handlers/        # 处理器
    │   └── main.yml
    ├── templates/       # Jinja2 模板
    │   └── nginx.conf.j2
    ├── files/           # 静态文件
    │   └── index.html
    ├── meta/            # 角色元数据
    │   └── main.yml
    └── tests/           # 测试
        └── test.yml
```

### 创建 Role

```yaml
# roles/nginx/defaults/main.yml
---
nginx_port: 80
nginx_worker_processes: auto
nginx_server_name: localhost
```

```yaml
# roles/nginx/tasks/main.yml
---
- name: 安装 Nginx
  apt:
    name: nginx
    state: present
    update_cache: yes

- name: 复制 Nginx 配置
  template:
    src: nginx.conf.j2
    dest: /etc/nginx/sites-available/default
  notify: 重启 Nginx

- name: 启用站点
  file:
    src: /etc/nginx/sites-available/default
    dest: /etc/nginx/sites-enabled/default
    state: link
  notify: 重启 Nginx

- name: 启动 Nginx
  service:
    name: nginx
    state: started
    enabled: yes
```

```yaml
# roles/nginx/handlers/main.yml
---
- name: 重启 Nginx
  service:
    name: nginx
    state: restarted
```

### 使用 Role

```yaml
# site.yml
---
- name: 配置 Web 服务器
  hosts: webservers
  become: yes
  roles:
    - nginx
    - monitoring
    - role: app
      vars:
        app_port: 8080
```

### 安装社区 Role

```bash
# 从 Ansible Galaxy 安装
ansible-galaxy install geerlingguy.docker

# 使用 requirements.yml 批量安装
# requirements.yml
---
roles:
  - name: geerlingguy.docker
    version: "6.1.0"
  - name: geerlingguy.nginx
    version: "3.2.0"

# 安装
ansible-galaxy install -r requirements.yml
```

---

## 11.6 Template（Jinja2 模板）

### Jinja2 基础

Ansible 使用 **Jinja2** 模板引擎，支持变量替换、条件判断、循环。

### 变量替换

```jinja2
# 简单变量
server_name {{ server_name }};
port {{ http_port }};

# 使用 Facts
hostname {{ ansible_facts['hostname'] }}
ip {{ ansible_facts['default_ipv4']['address'] }}

# 默认值
environment {{ environment | default('dev') }}
```

### 条件判断

```jinja2
{% if environment == "prod" %}
worker_processes 8;
{% elif environment == "staging" %}
worker_processes 4;
{% else %}
worker_processes 2;
{% endif %}

{% if ssl_enabled is defined and ssl_enabled %}
listen 443 ssl;
ssl_certificate {{ ssl_cert_path }};
ssl_certificate_key {{ ssl_key_path }};
{% endif %}
```

### 循环

```jinja2
# 遍历列表
{% for upstream in upstreams %}
server {{ upstream }}:8080;
{% endfor %}

# 带索引的循环
{% for server in servers %}
# Server {{ loop.index }}: {{ server }}
{% endfor %}
```

### 过滤器

```jinja2
# 默认值
{{ variable | default('default_value') }}

# 大小写转换
{{ name | upper }}
{{ name | lower }}

# JSON 格式化
{{ config | to_json }}
{{ config | to_nice_json }}

# 列表操作
{{ my_list | join(', ') }}
{{ my_list | sort }}
{{ my_list | unique }}
```

### 完整模板示例

```jinja2
# roles/nginx/templates/nginx.conf.j2
# Ansible 管理的配置文件 - 不要手动修改！

user www-data;
worker_processes {{ nginx_worker_processes | default('auto') }};
pid /run/nginx.pid;

events {
    worker_connections {{ nginx_worker_connections | default(1024) }};
}

http {
    sendfile on;
    tcp_nopush on;
    types_hash_max_size 2048;

    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    access_log /var/log/nginx/access.log;
    error_log /var/log/nginx/error.log;

    gzip on;
    gzip_types text/plain application/json application/javascript text/css;

    {% for site in nginx_sites %}
    server {
        listen {{ site.port | default(80) }};
        server_name {{ site.server_name }};
        root {{ site.root | default('/var/www/html') }};

        {% if site.ssl | default(false) %}
        listen 443 ssl;
        ssl_certificate {{ site.ssl_cert }};
        ssl_certificate_key {{ site.ssl_key }};
        {% endif %}

        location / {
            try_files $uri $uri/ /index.html;
        }

        {% if site.proxy_pass is defined %}
        location /api {
            proxy_pass {{ site.proxy_pass }};
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
        }
        {% endif %}
    }
    {% endfor %}
}
```

---

## 11.7 阿里云集成

### 动态 Inventory 配置

使用阿里云 API 自动获取 ECS 实例列表。

**方式 1：使用阿里云官方插件**

```yaml
# alicloud.yml - 动态 Inventory 配置
plugin: alibaba.alicloud.ecs
regions:
  - cn-hangzhou
  - cn-shanghai
keyed_groups:
  # 按标签分组
  - prefix: tag
    key: tags
  # 按地域分组
  - prefix: region
    key: region_id
compose:
  ansible_host: public_ip_address
```

```bash
# 设置环境变量
export ALICLOUD_ACCESS_KEY=your-access-key
export ALICLOUD_SECRET_KEY=your-secret-key

# 测试动态 Inventory
ansible-inventory -i alicloud.yml --list
```

**方式 2：使用自定义脚本**

```python
#!/usr/bin/env python3
# alicloud_inventory.py

import json
import os
from aliyunsdkcore.client import AcsClient
from aliyunsdkecs.request.v20140526.DescribeInstancesRequest import DescribeInstancesRequest

def get_instances():
    client = AcsClient(
        os.environ['ALICLOUD_ACCESS_KEY'],
        os.environ['ALICLOUD_SECRET_KEY'],
        'cn-hangzhou'
    )

    request = DescribeInstancesRequest()
    request.set_PageSize(100)
    response = json.loads(client.do_action_with_exception(request))

    inventory = {
        '_meta': {'hostvars': {}},
        'all': {'hosts': []},
        'webservers': {'hosts': []},
    }

    for instance in response['Instances']['Instance']:
        if instance['Status'] != 'Running':
            continue

        name = instance['InstanceName']
        public_ips = instance.get('PublicIpAddress', {}).get('IpAddress', [])
        if not public_ips:
            continue

        ip = public_ips[0]
        inventory['all']['hosts'].append(name)
        inventory['_meta']['hostvars'][name] = {
            'ansible_host': ip,
            'instance_id': instance['InstanceId'],
            'instance_type': instance['InstanceType'],
        }

        for tag in instance.get('Tags', {}).get('Tag', []):
            if tag['TagKey'] == 'Role':
                group = f"{tag['TagValue']}s"
                if group not in inventory:
                    inventory[group] = {'hosts': []}
                inventory[group]['hosts'].append(name)

    return inventory

if __name__ == '__main__':
    print(json.dumps(get_instances(), indent=2))
```

```bash
chmod +x alicloud_inventory.py
ansible-inventory -i alicloud_inventory.py --list
```

### 在 Playbook 中使用动态 Inventory

```yaml
# site.yml
---
- name: 配置所有 Web 服务器
  hosts: tag_Role_web    # 按标签选择
  become: yes
  roles:
    - nginx
    - monitoring

- name: 配置数据库服务器
  hosts: tag_Role_db
  become: yes
  roles:
    - postgresql
```

---

## 实验

### Lab 1: 编写 Playbook 批量配置 ECS（Nginx + 监控 Agent）

**目标**：编写完整的 Playbook，在多台 ECS 上部署 Nginx 和 Prometheus Node Exporter

**项目结构**：

```
ansible-lab/
├── inventory.ini
├── site.yml
├── roles/
│   ├── nginx/
│   │   ├── tasks/main.yml
│   │   ├── handlers/main.yml
│   │   ├── templates/
│   │   │   └── default.conf.j2
│   │   └── defaults/main.yml
│   └── node_exporter/
│       ├── tasks/main.yml
│       ├── handlers/main.yml
│       └── defaults/main.yml
└── group_vars/
    └── webservers.yml
```

**Nginx Role**：

```yaml
# roles/nginx/tasks/main.yml
---
- name: 安装 Nginx
  apt:
    name: nginx
    state: present
    update_cache: yes

- name: 部署站点配置
  template:
    src: default.conf.j2
    dest: /etc/nginx/sites-available/app.conf
  notify: 重载 Nginx

- name: 启用站点
  file:
    src: /etc/nginx/sites-available/app.conf
    dest: /etc/nginx/sites-enabled/app.conf
    state: link
  notify: 重载 Nginx

- name: 启动 Nginx
  service:
    name: nginx
    state: started
    enabled: yes
```

```yaml
# roles/nginx/handlers/main.yml
---
- name: 重载 Nginx
  service:
    name: nginx
    state: reloaded
```

**Node Exporter Role**：

```yaml
# roles/node_exporter/tasks/main.yml
---
- name: 创建 node_exporter 用户
  user:
    name: node_exporter
    shell: /bin/false
    system: yes

- name: 下载 Node Exporter
  get_url:
    url: "https://github.com/prometheus/node_exporter/releases/download/v{{ node_exporter_version }}/node_exporter-{{ node_exporter_version }}.linux-amd64.tar.gz"
    dest: /tmp/node_exporter.tar.gz

- name: 解压并安装
  unarchive:
    src: /tmp/node_exporter.tar.gz
    dest: /tmp/
    remote_src: yes

- name: 复制二进制文件
  copy:
    src: "/tmp/node_exporter-{{ node_exporter_version }}.linux-amd64/node_exporter"
    dest: /usr/local/bin/
    mode: '0755'
    remote_src: yes

- name: 创建 systemd 服务
  copy:
    content: |
      [Unit]
      Description=Node Exporter
      After=network.target

      [Service]
      User=node_exporter
      ExecStart=/usr/local/bin/node_exporter --web.listen-address=:{{ node_exporter_port }}
      Restart=always

      [Install]
      WantedBy=multi-user.target
    dest: /etc/systemd/system/node_exporter.service
  notify: 重启 Node Exporter

- name: 启动 Node Exporter
  systemd:
    name: node_exporter
    state: started
    enabled: yes
    daemon_reload: yes
```

**主 Playbook**：

```yaml
# site.yml
---
- name: 配置 Web 服务器
  hosts: webservers
  become: yes
  gather_facts: yes
  vars:
    environment: production
  roles:
    - nginx
    - node_exporter
  post_tasks:
    - name: 验证 Nginx 运行
      uri:
        url: http://localhost/health
        status_code: 200
      register: health_check
    - name: 显示检查结果
      debug:
        msg: "{{ ansible_facts['hostname'] }} - Nginx: {{ health_check.status }}"
```

**执行**：

```bash
ansible-playbook site.yml -i inventory.ini --syntax-check  # 检查语法
ansible-playbook site.yml -i inventory.ini --check          # 预览变更
ansible-playbook site.yml -i inventory.ini -v               # 执行部署
```

详见 [labs/01-ansible-playbook.md](labs/01-ansible-playbook.md)

### Cloud-lab: 使用阿里云动态 Inventory

**目标**：配置阿里云动态 Inventory，自动发现 ECS 实例并执行 Playbook

**步骤**：

1. **创建 RAM 用户**，授予 `AliyunECSReadOnlyAccess` 权限
2. **配置环境变量**

```bash
export ALICLOUD_ACCESS_KEY="your-access-key"
export ALICLOUD_SECRET_KEY="your-secret-key"
export ALICLOUD_REGION="cn-hangzhou"
```

3. **为 ECS 打标签**

```bash
aliyun ecs TagResources --RegionId cn-hangzhou \
  --ResourceId.1 i-bp1xxxxxxxxxxxxx \
  --Tag.1.Key Role --Tag.1.Value web
```

4. **验证并使用动态 Inventory**

```bash
ansible-inventory -i inventory/alicloud.yml --graph
ansible-playbook site.yml -i inventory/alicloud.yml --limit tag_Role_web
```

详见 [cloud-lab/dynamic-inventory.md](cloud-lab/dynamic-inventory.md)

---

## 总结

本模块学习了 Ansible 配置管理的核心概念和实践：

- **架构**：Control Node、Managed Node、无代理 SSH
- **Inventory**：静态/动态主机清单
- **Ad-hoc 命令**：快速执行一次性任务
- **Playbook**：声明式自动化定义
- **Role**：标准化项目结构
- **Template**：Jinja2 动态配置
- **阿里云集成**：动态 Inventory 自动发现

完成本模块后，你应该能够：
- 编写 Playbook 自动化配置服务器
- 设计可复用的 Ansible Role
- 使用阿里云动态 Inventory 管理 ECS
- 结合 Terraform + Ansible 实现完整自动化

---

## 下一步

- 自测清单 -> [checkpoint.md](checkpoint.md)
- 下一模块 -> [Module 12: 监控体系](../12-monitoring/)
