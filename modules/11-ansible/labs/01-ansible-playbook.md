# 实验：Ansible Playbook 编写

> 预计时间：60 分钟

## 实验目标

在本实验中，你将学习：

- 编写完整的 Ansible Playbook 配置 ECS 实例
- 使用 Role 组织任务、模板、处理器和默认变量
- 使用 Jinja2 Template 动态生成 Nginx 配置文件
- 使用 Handler 实现配置变更后的服务自动重载
- 部署一个示例 Web 应用并配置防火墙规则
- 配置 logrotate 实现日志自动轮转
- 掌握 Playbook 的调试和执行技巧

---

## 前置条件

1. **控制节点**：一台 Linux 机器（可以是本地机器或 ECS），已安装 Ansible >= 2.14
2. **被管节点**：至少 1 台 ECS 实例（Ubuntu 22.04），可从控制节点通过 SSH 访问
3. **SSH 密钥**：控制节点已配置到被管节点的 SSH 免密登录
4. **网络**：被管节点安全组已开放 SSH（22）、HTTP（80）端口

安装 Ansible（控制节点）：

```bash
# Ubuntu
sudo apt update && sudo apt install -y ansible

# 或使用 pip
pip3 install ansible

# 验证
ansible --version
```

---

## 详细步骤

### 步骤 1：创建项目结构

```bash
mkdir -p ~/ansible-lab && cd ~/ansible-lab

# 创建目录结构
mkdir -p roles/nginx/{tasks,handlers,templates,defaults,files}
mkdir -p roles/webapp/{tasks,handlers,templates,defaults,files}
mkdir -p roles/firewall/{tasks,handlers,defaults}
mkdir -p roles/logrotate/{tasks,templates,defaults}
mkdir -p group_vars
```

最终目录结构：

```
ansible-lab/
├── inventory.ini
├── site.yml
├── group_vars/
│   └── webservers.yml
├── roles/
│   ├── nginx/          # Nginx 安装与配置
│   ├── webapp/         # Web 应用部署
│   ├── firewall/       # 防火墙配置
│   └── logrotate/      # 日志轮转配置
```

### 步骤 2：编写 Inventory

```ini
# inventory.ini
[webservers]
web1 ansible_host=<ECS公网IP> ansible_user=root ansible_ssh_private_key_file=~/.ssh/id_rsa

[webservers:vars]
ansible_python_interpreter=/usr/bin/python3
```

> 将 `<ECS公网IP>` 替换为你的 ECS 实际公网 IP。

验证连通性：

```bash
ansible all -m ping -i inventory.ini
# web1 | SUCCESS => {"changed": false, "ping": "pong"}
```

### 步骤 3：编写 group_vars

```yaml
# group_vars/webservers.yml
---
# 全局变量
environment: production
app_name: myapp
app_port: 8080

# Nginx 配置
nginx_worker_processes: auto
nginx_worker_connections: 1024
nginx_server_name: "{{ ansible_facts['default_ipv4']['address'] | default('localhost') }}"

# Web 应用配置
webapp_version: "1.0.0"
webapp_repo: "https://github.com/example/simple-webapp.git"
webapp_dir: /opt/myapp

# 日志配置
log_retention_days: 30
log_max_size: "100M"
```

### 步骤 4：编写 Nginx Role

**默认变量**：

```yaml
# roles/nginx/defaults/main.yml
---
nginx_port: 80
nginx_worker_processes: auto
nginx_worker_connections: 1024
nginx_server_name: localhost
nginx_enable_gzip: true
```

**任务**：

```yaml
# roles/nginx/tasks/main.yml
---
- name: 更新 apt 缓存
  apt:
    update_cache: yes
    cache_valid_time: 3600

- name: 安装 Nginx
  apt:
    name: nginx
    state: present

- name: 删除默认站点配置
  file:
    path: /etc/nginx/sites-enabled/default
    state: absent
  notify: 重载 Nginx

- name: 部署站点配置
  template:
    src: site.conf.j2
    dest: /etc/nginx/sites-available/{{ app_name }}.conf
    owner: root
    group: root
    mode: '0644'
  notify: 重载 Nginx

- name: 启用站点
  file:
    src: /etc/nginx/sites-available/{{ app_name }}.conf
    dest: /etc/nginx/sites-enabled/{{ app_name }}.conf
    state: link
  notify: 重载 Nginx

- name: 部署首页文件
  copy:
    src: index.html
    dest: /var/www/html/index.html
    owner: www-data
    group: www-data
    mode: '0644'

- name: 创建日志目录
  file:
    path: /var/log/nginx/{{ app_name }}
    state: directory
    owner: www-data
    group: www-data
    mode: '0755'

- name: 启动 Nginx 并设置开机启动
  service:
    name: nginx
    state: started
    enabled: yes

- name: 验证 Nginx 运行状态
  uri:
    url: "http://localhost:{{ nginx_port }}/"
    status_code: 200
  register: nginx_check
  ignore_errors: yes

- name: 显示 Nginx 状态
  debug:
    msg: "Nginx 状态: {{ '正常' if nginx_check.status == 200 else '异常' }}"
```

**Jinja2 模板**：

```jinja2
# roles/nginx/templates/site.conf.j2
# 由 Ansible 自动管理 - 请勿手动修改
# 环境: {{ environment }}

upstream {{ app_name }}_backend {
    server 127.0.0.1:{{ app_port }};
    keepalive 32;
}

server {
    listen {{ nginx_port }};
    server_name {{ nginx_server_name }};

    # 访问日志
    access_log /var/log/nginx/{{ app_name }}/access.log;
    error_log  /var/log/nginx/{{ app_name }}/error.log;

    # 静态文件
    root /var/www/html;
    index index.html;

    # 静态资源直接返回
    location /static/ {
        expires 30d;
        add_header Cache-Control "public, immutable";
    }

    # API 请求代理到后端
    location /api/ {
        proxy_pass http://{{ app_name }}_backend;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_connect_timeout 5s;
        proxy_read_timeout 30s;
    }

    # 健康检查端点
    location /health {
        access_log off;
        return 200 '{"status":"ok","environment":"{{ environment }}"}';
        add_header Content-Type application/json;
    }

    # 首页
    location / {
        try_files $uri $uri/ /index.html;
    }

{% if nginx_enable_gzip %}
    # Gzip 压缩
    gzip on;
    gzip_types text/plain application/json application/javascript text/css;
    gzip_min_length 1000;
{% endif %}
}
```

**Handler**：

```yaml
# roles/nginx/handlers/main.yml
---
- name: 重载 Nginx
  service:
    name: nginx
    state: reloaded

- name: 重启 Nginx
  service:
    name: nginx
    state: restarted
```

**静态文件**：

```html
<!-- roles/nginx/files/index.html -->
<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <title>DevOps Learner - Web App</title>
    <style>
        body { font-family: sans-serif; max-width: 800px; margin: 50px auto; }
        .status { color: #2ecc71; font-size: 1.2em; }
    </style>
</head>
<body>
    <h1>DevOps Learner</h1>
    <p class="status">Web 应用部署成功！由 Ansible 自动配置。</p>
    <p>环境: {{ environment }}</p>
</body>
</html>
```

### 步骤 5：编写 Web App Role

**默认变量**：

```yaml
# roles/webapp/defaults/main.yml
---
webapp_port: 8080
webapp_user: appuser
webapp_dir: /opt/myapp
```

**任务**：

```yaml
# roles/webapp/tasks/main.yml
---
- name: 创建应用用户
  user:
    name: "{{ webapp_user }}"
    shell: /bin/bash
    system: yes
    create_home: no

- name: 创建应用目录
  file:
    path: "{{ webapp_dir }}"
    state: directory
    owner: "{{ webapp_user }}"
    mode: '0755'

- name: 部署应用文件
  copy:
    src: app.py
    dest: "{{ webapp_dir }}/app.py"
    owner: "{{ webapp_user }}"
    mode: '0644'
  notify: 重启 Web App

- name: 部署应用配置
  template:
    src: app.conf.j2
    dest: "{{ webapp_dir }}/app.conf"
    owner: "{{ webapp_user }}"
    mode: '0644'
  notify: 重启 Web App

- name: 安装 Python 依赖
  apt:
    name:
      - python3
      - python3-pip
    state: present

- name: 安装 Flask
  pip:
    name: flask
    state: present

- name: 部署 systemd 服务
  template:
    src: webapp.service.j2
    dest: /etc/systemd/system/webapp.service
  notify: 重启 Web App

- name: 启动 Web App
  systemd:
    name: webapp
    state: started
    enabled: yes
    daemon_reload: yes
```

**应用文件**：

```python
#!/usr/bin/env python3
# roles/webapp/files/app.py
from flask import Flask, jsonify
import os
import datetime

app = Flask(__name__)

@app.route('/api/health')
def health():
    return jsonify({
        'status': 'healthy',
        'timestamp': datetime.datetime.now().isoformat(),
        'hostname': os.uname().nodename,
        'environment': os.environ.get('APP_ENV', 'unknown')
    })

@app.route('/api/info')
def info():
    return jsonify({
        'app': 'myapp',
        'version': '1.0.0',
        'python': '3.x'
    })

if __name__ == '__main__':
    port = int(os.environ.get('APP_PORT', 8080))
    app.run(host='0.0.0.0', port=port)
```

**应用配置模板**：

```ini
# roles/webapp/templates/app.conf.j2
[app]
name = {{ app_name }}
environment = {{ environment }}
port = {{ webapp_port }}
log_level = info
log_dir = /var/log/{{ app_name }}
```

**systemd 服务模板**：

```ini
# roles/webapp/templates/webapp.service.j2
[Unit]
Description={{ app_name }} Web Application
After=network.target

[Service]
Type=simple
User={{ webapp_user }}
WorkingDirectory={{ webapp_dir }}
Environment=APP_PORT={{ webapp_port }}
Environment=APP_ENV={{ environment }}
ExecStart=/usr/bin/python3 {{ webapp_dir }}/app.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

**Handler**：

```yaml
# roles/webapp/handlers/main.yml
---
- name: 重启 Web App
  systemd:
    name: webapp
    state: restarted
    daemon_reload: yes
```

### 步骤 6：编写 Firewall Role

```yaml
# roles/firewall/defaults/main.yml
---
firewall_allowed_ports:
  - { port: "22", proto: "tcp", comment: "SSH" }
  - { port: "80", proto: "tcp", comment: "HTTP" }
  - { port: "443", proto: "tcp", comment: "HTTPS" }
```

```yaml
# roles/firewall/tasks/main.yml
---
- name: 安装 UFW
  apt:
    name: ufw
    state: present

- name: 重置 UFW 规则
  ufw:
    state: reset

- name: 允许 SSH 连接
  ufw:
    rule: allow
    port: "22"
    proto: tcp
    comment: SSH

- name: 允许 HTTP
  ufw:
    rule: allow
    port: "80"
    proto: tcp
    comment: HTTP

- name: 允许 HTTPS
  ufw:
    rule: allow
    port: "443"
    proto: tcp
    comment: HTTPS

- name: 设置默认策略 - 拒绝入站
  ufw:
    direction: incoming
    policy: deny

- name: 设置默认策略 - 允许出站
  ufw:
    direction: outgoing
    policy: allow

- name: 启用 UFW
  ufw:
    state: enabled
```

### 步骤 7：编写 Logrotate Role

```yaml
# roles/logrotate/defaults/main.yml
---
log_retention_days: 30
log_max_size: "100M"
log_rotate_frequency: daily
```

```yaml
# roles/logrotate/tasks/main.yml
---
- name: 安装 logrotate
  apt:
    name: logrotate
    state: present

- name: 配置 Nginx 日志轮转
  template:
    src: nginx-logrotate.j2
    dest: /etc/logrotate.d/nginx-custom
    owner: root
    group: root
    mode: '0644'

- name: 配置应用日志轮转
  template:
    src: app-logrotate.j2
    dest: /etc/logrotate.d/{{ app_name }}
    owner: root
    group: root
    mode: '0644'
```

```jinja2
# roles/logrotate/templates/nginx-logrotate.j2
/var/log/nginx/{{ app_name }}/*.log {
    {{ log_rotate_frequency }}
    missingok
    rotate {{ log_retention_days }}
    compress
    delaycompress
    notifempty
    maxsize {{ log_max_size }}
    create 0640 www-data www-data
    sharedscripts
    postrotate
        [ -f /var/run/nginx.pid ] && kill -USR1 $(cat /var/run/nginx.pid)
    endscript
}
```

```jinja2
# roles/logrotate/templates/app-logrotate.j2
/var/log/{{ app_name }}/*.log {
    {{ log_rotate_frequency }}
    missingok
    rotate {{ log_retention_days }}
    compress
    delaycompress
    notifempty
    maxsize {{ log_max_size }}
    create 0640 {{ webapp_user }} {{ webapp_user }}
}
```

### 步骤 8：编写主 Playbook

```yaml
# site.yml
---
- name: 配置 Web 服务器完整环境
  hosts: webservers
  become: yes
  gather_facts: yes

  pre_tasks:
    - name: 显示部署信息
      debug:
        msg: |
          ================================
          正在部署 {{ app_name }} 到 {{ environment }} 环境
          目标主机: {{ ansible_facts['hostname'] }}
          IP: {{ ansible_facts['default_ipv4']['address'] | default('N/A') }}
          ================================

  roles:
    - role: firewall
      tags: firewall
    - role: nginx
      tags: nginx
    - role: webapp
      tags: webapp
    - role: logrotate
      tags: logrotate

  post_tasks:
    - name: 验证 Nginx 服务
      uri:
        url: "http://localhost/health"
        status_code: 200
      register: nginx_health

    - name: 验证 Web App
      uri:
        url: "http://localhost/api/health"
        status_code: 200
      register: app_health

    - name: 显示部署结果
      debug:
        msg: |
          ================================
          部署完成！
          Nginx: {{ '正常' if nginx_health.status == 200 else '异常' }}
          Web App: {{ '正常' if app_health.status == 200 else '异常' }}
          访问地址: http://{{ ansible_facts['default_ipv4']['address'] | default('localhost') }}/
          ================================
```

### 步骤 9：执行 Playbook

```bash
# 语法检查
ansible-playbook site.yml -i inventory.ini --syntax-check

# 预览变更（不实际执行）
ansible-playbook site.yml -i inventory.ini --check --diff

# 执行部署
ansible-playbook site.yml -i inventory.ini -v

# 只执行特定 Role
ansible-playbook site.yml -i inventory.ini --tags "nginx"

# 跳过特定 Role
ansible-playbook site.yml -i inventory.ini --skip-tags "firewall"
```

### 步骤 10：验证部署结果

```bash
# 测试 Nginx
curl http://<ECS公网IP>/health
# {"status":"ok","environment":"production"}

# 测试 Web App API
curl http://<ECS公网IP>/api/health
# {"status":"healthy","timestamp":"2024-01-15T10:30:00","hostname":"web1"}

# 测试首页
curl http://<ECS公网IP>/

# 检查防火墙
ssh root@<ECS公网IP> "sudo ufw status verbose"

# 检查日志轮转配置
ssh root@<ECS公网IP> "logrotate -d /etc/logrotate.d/nginx-custom"

# 再次运行 Playbook 验证幂等性
ansible-playbook site.yml -i inventory.ini
# 应该显示所有 task 都是 ok，没有 changed
```

---

## 验证方法

完成实验后，检查以下项目：

- [ ] `ansible-playbook --syntax-check` 通过
- [ ] Playbook 执行成功，无报错
- [ ] Nginx 安装并运行，`/health` 端点返回 200
- [ ] Web App 运行，`/api/health` 端点返回 JSON
- [ ] Nginx 配置由 Jinja2 模板生成，包含正确的变量值
- [ ] UFW 防火墙已启用，仅开放 22/80/443 端口
- [ ] logrotate 配置文件已部署
- [ ] 再次运行 Playbook 显示幂等性（changed=0）
- [ ] Handler 仅在配置变更时触发

---

## 思考题

1. **幂等性**：为什么第二次运行 Playbook 时所有 task 都显示 `ok` 而不是 `changed`？Ansible 的各模块是如何实现幂等性的？哪些模块可能不具备幂等性？

2. **Handler 机制**：如果 Nginx 配置被修改了 3 次，Handler 会触发几次？为什么 Handler 只在 Play 末尾执行？如何强制立即触发 Handler？

3. **Role 的优势**：对比把所有任务写在一个大 Playbook 中，使用 Role 有哪些好处？在什么规模的项目中应该开始使用 Role？

4. **Template vs Copy**：`template` 模块和 `copy` 模块有什么区别？什么时候用 `template`，什么时候用 `copy`？

5. **错误处理**：如果 Web App 启动失败，如何确保 Playbook 能够优雅地处理这个错误并给出有用的提示？（提示：`block/rescue`、`ignore_errors`、`failed_when`）

---

## 清理步骤

```bash
# 1. 在被管节点上停止服务
ssh root@<ECS公网IP> "systemctl stop webapp nginx; ufw disable"

# 2. 清理应用文件
ssh root@<ECS公网IP> "rm -rf /opt/myapp /etc/systemd/system/webapp.service"

# 3. 卸载 Nginx（可选）
ssh root@<ECS公网IP> "apt remove -y nginx && apt autoremove -y"

# 4. 清理本地项目（可选）
cd ~
rm -rf ~/ansible-lab

# 5. 如果是实验 ECS，可以直接释放实例
```
