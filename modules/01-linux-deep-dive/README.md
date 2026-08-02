# Module 01: Linux 进阶

> 预计学习时间：7 天
>
> 本模块从"会用 Linux"提升到"能管理 Linux 服务器"。你将掌握 systemd 服务管理、用户权限体系、存储管理、进程排查、日志系统，并在阿里云 ECS 上完成实战。

## 目录

- [1. systemd 服务管理](#1-systemd-服务管理)
  - [1.1 为什么需要 systemd](#11-为什么需要-systemd)
  - [1.2 Unit 类型与状态](#12-unit-类型与状态)
  - [1.3 systemctl 常用命令](#13-systemctl-常用命令)
  - [1.4 编写自定义 Service Unit](#14-编写自定义-service-unit)
  - [1.5 Target 与启动流程](#15-target-与启动流程)
  - [1.6 依赖管理与启动顺序](#16-依赖管理与启动顺序)
- [2. 用户与权限体系](#2-用户与权限体系)
  - [2.1 用户与组的概念](#21-用户与组的概念)
  - [2.2 用户管理命令](#22-用户管理命令)
  - [2.3 文件权限详解](#23-文件权限详解)
  - [2.4 ACL 访问控制列表](#24-acl-访问控制列表)
  - [2.5 sudo 与 sudoers 配置](#25-sudo-与-sudoers-配置)
  - [2.6 PAM 基础](#26-pam-基础)
- [3. 存储管理](#3-存储管理)
  - [3.1 磁盘与分区基础](#31-磁盘与分区基础)
  - [3.2 fdisk 分区操作](#32-fdisk-分区操作)
  - [3.3 文件系统 mkfs](#33-文件系统-mkfs)
  - [3.4 挂载 mount 与 fstab](#34-挂载-mount-与-fstab)
  - [3.5 LVM 逻辑卷管理](#35-lvm-逻辑卷管理)
- [4. 进程管理与性能排查](#4-进程管理与性能排查)
  - [4.1 进程概念与查看](#41-进程概念与查看)
  - [4.2 top 与 htop 详解](#42-top-与-htop-详解)
  - [4.3 vmstat 与 iostat](#43-vmstat-与-iostat)
  - [4.4 进程控制：kill, nice, renice](#44-进程控制kill-nice-renice)
  - [4.5 性能排查实战思路](#45-性能排查实战思路)
- [5. 日志系统](#5-日志系统)
  - [5.1 /var/log 目录结构](#51-varlog-目录结构)
  - [5.2 journald 与 journalctl](#52-journald-与-journalctl)
  - [5.3 rsyslog 基础](#53-rsyslog-基础)
  - [5.4 logrotate 日志轮转](#54-logrotate-日志轮转)
- [6. 阿里云集成](#6-阿里云集成)
  - [6.1 ECS 实例创建](#61-ecs-实例创建)
  - [6.2 SSH 密钥对配置](#62-ssh-密钥对配置)
  - [6.3 安全组规则](#63-安全组规则)
- [7. 动手实验](#7-动手实验)
  - [Lab 1: 配置 LAMP 环境](#lab-1-配置-lamp-环境)
  - [Lab 2: 创建自定义 systemd service](#lab-2-创建自定义-systemd-service)
  - [Lab 3: 配置 logrotate](#lab-3-配置-logrotate)
  - [Cloud-Lab: 创建 ECS 并配置安全访问](#cloud-lab-创建-ecs-并配置安全访问)
- [8. 本模块小结](#8-本模块小结)

---

## 1. systemd 服务管理

### 1.1 为什么需要 systemd

在传统 Linux 中，服务管理使用 SysVinit（`/etc/init.d/` 脚本）。这种方式有几个问题：

- 启动是串行的，速度慢
- 脚本风格不统一，容易出错
- 没有统一的依赖管理

**systemd** 是现代 Linux 的初始化系统（init system），2015 年后成为主流发行版（CentOS 7+、Ubuntu 16.04+、Debian 8+）的默认选择。它的核心优势：

- **并行启动**：通过依赖关系图并行启动服务
- **统一管理**：所有服务用统一的 unit file 描述
- **按需启动**：支持 socket 激活、路径激活等
- **进程追踪**：通过 cgroup 追踪所有子进程
- **日志集成**：内置 journald 日志系统

> **关键概念**：systemd 是 PID 1 进程（系统启动后的第一个用户空间进程），负责启动和管理整个用户空间服务。

```
系统启动流程（简化）：
  BIOS/UEFI → Bootloader (GRUB) → Kernel → systemd (PID 1)
    → 读取 default.target
    → 按依赖启动各种 unit（服务、挂载、socket...）
    → 系统进入可用状态
```

### 1.2 Unit 类型与状态

systemd 用 **unit**（单元）来管理各种系统资源。常见的 unit 类型：

| Unit 类型 | 后缀 | 说明 | 示例 |
|-----------|------|------|------|
| Service | `.service` | 后台服务 | `nginx.service` |
| Socket | `.socket` | 进程间通信 socket | `docker.socket` |
| Target | `.target` | 一组 unit 的集合（类似 runlevel） | `multi-user.target` |
| Mount | `.mount` | 文件系统挂载点 | `home.mount` |
| Timer | `.timer` | 定时任务（替代 cron） | `logrotate.timer` |
| Path | `.path` | 监控文件路径变化 | `cups.path` |

每个 unit 有若干状态，最关键的两个维度：

**Active 状态**（当前运行状态）：
- `active (running)` — 正在运行
- `active (exited)` — 一次性执行完毕（如系统配置脚本）
- `active (waiting)` — 已加载，等待触发（如 timer）
- `inactive` — 未运行
- `failed` — 启动失败

**Load 状态**：
- `loaded` — 配置已加载
- `not-found` — unit 文件未找到
- `masked` — 被屏蔽（软链接到 /dev/null，无法启动）
- `error` — 加载出错

### 1.3 systemctl 常用命令

`systemctl` 是管理 systemd 的核心命令。

```bash
# ===== 服务生命周期 =====
systemctl start nginx          # 启动服务
systemctl stop nginx           # 停止服务
systemctl restart nginx        # 重启服务
systemctl reload nginx         # 重新加载配置（不中断服务）
systemctl try-restart nginx    # 仅在服务运行时重启

# ===== 启用/禁用（开机自启） =====
systemctl enable nginx         # 设置开机自启（创建 symlink）
systemctl disable nginx        # 取消开机自启（删除 symlink）
systemctl enable --now nginx   # 立即启动 + 设置开机自启（常用！）

# ===== 状态查看 =====
systemctl status nginx         # 查看服务状态（最常用）
systemctl is-active nginx      # 仅返回 active/inactive/failed
systemctl is-enabled nginx     # 仅返回 enabled/disabled/masked
systemctl list-units --type=service          # 列出所有已加载的 service
systemctl list-units --type=service --all    # 列出所有 service（含 inactive）
systemctl list-unit-files --type=service     # 列出所有 unit 文件及其启用状态

# ===== 失败处理 =====
systemctl list-units --failed    # 列出所有失败的 unit
systemctl reset-failed nginx     # 重置 failed 状态

# ===== 屏蔽与取消屏蔽 =====
systemctl mask nginx           # 屏蔽服务（无法启动，即使被依赖）
systemctl unmask nginx         # 取消屏蔽
```

**`systemctl status` 输出解读**：

```
$ systemctl status nginx
● nginx.service - The nginx HTTP and reverse proxy server
   Loaded: loaded (/usr/lib/systemd/system/nginx.service; enabled; vendor preset: disabled)
   Active: active (running) since Mon 2025-01-06 10:00:00 CST; 2h ago
  Process: 1234 ExecStartPre=/usr/sbin/nginx -t (code=exited, status=0/SUCCESS)
 Main PID: 1235 (nginx)
    Tasks: 3
   Memory: 5.2M
   CGroup: /system.slice/nginx.service
           ├─1235 nginx: master process /usr/sbin/nginx
           ├─1236 nginx: worker process
           └─1237 nginx: worker process

Jan 06 10:00:00 ecs-001 systemd[1]: Starting The nginx HTTP and reverse proxy server...
Jan 06 10:00:00 ecs-001 nginx[1235]: nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
Jan 06 10:00:00 ecs-001 systemd[1]: Started The nginx HTTP and reverse proxy server.
```

各字段含义：
- **Loaded**：unit 文件路径，是否 enabled
- **Active**：当前状态和启动时间
- **Process**：启动前/后执行的命令及退出码
- **Main PID**：主进程 PID
- **Tasks/Memory/CGroup**：资源使用情况
- 最后几行：最近的日志（来自 journald）

### 1.4 编写自定义 Service Unit

unit file 存放在以下目录（优先级从高到低）：

| 路径 | 说明 |
|------|------|
| `/etc/systemd/system/` | 管理员自定义（优先级最高） |
| `/run/systemd/system/` | 运行时生成的（临时） |
| `/usr/lib/systemd/system/` | 软件包安装的（默认） |

一个典型的 service unit file 示例：

```ini
# /etc/systemd/system/myapp.service

[Unit]
Description=My Custom Application Service
Documentation=https://example.com/docs
After=network.target mysqld.service
Wants=mysqld.service

[Service]
# 运行用户
User=appuser
Group=appgroup

# 工作目录
WorkingDirectory=/opt/myapp

# 启动命令
ExecStart=/opt/myapp/bin/start.sh --config /etc/myapp/config.yml

# 优雅停止
ExecStop=/bin/kill -SIGTERM $MAINPID
ExecReload=/bin/kill -SIGHUP $MAINPID

# 重启策略
Restart=on-failure
RestartSec=5s
StartLimitBurst=3
StartLimitIntervalSec=60s

# 环境变量
Environment=NODE_ENV=production
EnvironmentFile=/etc/myapp/env

# 资源限制
LimitNOFILE=65536

# 安全加固
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true

# 日志
StandardOutput=journal
StandardError=journal
SyslogIdentifier=myapp

[Install]
WantedBy=multi-user.target
```

**关键字段详解**：

`[Unit]` 段：
- `After=` — 在指定 unit **之后**启动（仅控制顺序，不要求对方运行）
- `Requires=` — 依赖的 unit 必须同时运行，对方停止时本 unit 也停止
- `Wants=` — 弱依赖，对方停止时本 unit 不受影响
- `ConditionPathExists=` — 条件启动，路径不存在则跳过

`[Service]` 段：
- `Type=` — 服务类型：
  - `simple`（默认）— ExecStart 即主进程
  - `forking` — ExecStart 后 fork 出子进程（传统 daemon）
  - `oneshot` — 一次性执行，ExecStart 退出即完成
  - `notify` — 类似 simple，但通过 sd_notify 通知就绪
- `Restart=` — 重启策略：
  - `no` — 不自动重启
  - `on-failure` — 非正常退出时重启（退出码非 0 或收到信号）
  - `always` — 总是重启
  - `on-success` — 仅在正常退出时重启

编写完成后：

```bash
# 1. 重新加载 systemd 配置（每次修改 unit file 后必须执行）
systemctl daemon-reload

# 2. 启用并启动
systemctl enable --now myapp

# 3. 查看状态
systemctl status myapp

# 4. 查看完整 unit 配置（含默认值）
systemctl cat myapp

# 5. 查看启动耗时
systemd-analyze blame | head -20
```

### 1.5 Target 与启动流程

**Target** 是一组 unit 的集合，类似于 SysVinit 的 runlevel，但更灵活。

| Target | 等价 runlevel | 说明 |
|--------|--------------|------|
| `poweroff.target` | 0 | 关机 |
| `rescue.target` | 1 | 单用户/救援模式 |
| `multi-user.target` | 3 | 多用户命令行（服务器常用） |
| `graphical.target` | 5 | 图形界面 |
| `reboot.target` | 6 | 重启 |

```bash
# 查看默认 target
systemctl get-default

# 设置默认 target
systemctl set-default multi-user.target

# 查看某个 target 包含哪些 unit
systemctl list-dependencies multi-user.target

# 临时切换 target
systemctl isolate rescue.target    # 进入救援模式（会停止其他服务！）
```

### 1.6 依赖管理与启动顺序

systemd 的依赖关系图决定了服务的启动顺序：

```
                    multi-user.target
                    /       |        \
              network.target  sshd.service  crond.service
                    |
              network-online.target
                    |
              NetworkManager.service
```

常用依赖指令：

```ini
# 强依赖：B 需要 A 运行
Requires=A.service    # A 停止则 B 也停止
BindsTo=A.service     # 更严格，A 异常退出则 B 也停止

# 弱依赖
Wants=A.service       # A 启动失败不影响 B

# 顺序控制（不要求对方运行，仅控制先后）
After=A.service       # 在 A 之后启动
Before=A.service      # 在 A 之前启动

# 冲突
Conflicts=A.service   # 不能与 A 同时运行
```

> **常见误区**：`After=` 只控制顺序，不保证对方启动成功。如果需要对方确实运行，应配合 `Requires=` 或 `Wants=` 使用。

---

## 2. 用户与权限体系

### 2.1 用户与组的概念

Linux 中每个进程都属于某个用户和组。用户系统通过数字 ID 标识：

- **UID**（User ID）：用户唯一标识
  - `0` = root（超级管理员）
  - `1-999` = 系统用户（服务账号，如 nginx、mysql）
  - `1000+` = 普通用户
- **GID**（Group ID）：组唯一标识

关键文件：

```bash
# /etc/passwd — 用户信息（所有人可读）
# 格式：用户名:密码占位:UID:GID:描述:家目录:登录 Shell
root:x:0:0:root:/root:/bin/bash
nginx:x:996:994:Nginx web server:/var/cache/nginx:/sbin/nologin
alice:x:1001:1001:Alice Chen:/home/alice:/bin/bash

# /etc/shadow — 密码哈希（仅 root 可读）
# 格式：用户名:密码哈希:最后修改日期:最小间隔:最大间隔:警告期:不活跃期:过期日期
root:$6$xyz...:19000:0:99999:7:::

# /etc/group — 组信息
# 格式：组名:密码:GID:组成员列表
wheel:x:10:alice,bob
developers:x:1002:alice,charlie
```

### 2.2 用户管理命令

```bash
# ===== 用户管理 =====
useradd alice                          # 创建用户（使用默认值）
useradd -u 2001 -g developers -G wheel,sudo -s /bin/bash -c "Alice Chen" alice
                                       # 指定 UID、主组、附加组、Shell、描述
useradd -r -s /sbin/nologin appuser    # 创建系统用户（无登录权限）
usermod -aG docker alice               # 将用户添加到附加组（-a 追加，-G 指定组）
usermod -s /bin/zsh alice              # 修改登录 Shell
usermod -L alice                       # 锁定账户（密码前加 !）
usermod -U alice                       # 解锁账户
userdel alice                          # 删除用户
userdel -r alice                       # 删除用户及其家目录

# 查看用户信息
id alice                               # UID、GID、所属组
groups alice                           # 所属的所有组
whoami                                 # 当前用户名
finger alice                           # 详细信息（需安装 finger）

# 密码管理
passwd alice                           # 修改用户密码
passwd -l alice                        # 锁定密码
passwd -S alice                        # 查看密码状态

# ===== 组管理 =====
groupadd developers                    # 创建组
groupmod -n devs developers            # 重命名组
groupdel developers                    # 删除组
gpasswd -a alice developers            # 将用户加入组
gpasswd -A alice developers            # 设置组管理员
```

**`/etc/login.defs`** — 用户默认配置：

```bash
# 查看默认值
grep -v '^#' /etc/login.defs | grep -v '^$'

# 关键配置项
UID_MIN  1000       # 普通用户最小 UID
UID_MAX  60000      # 普通用户最大 UID
CREATE_HOME yes      # useradd 是否自动创建家目录
USERGROUPS_ENAB yes  # 删除用户时是否同时删除同名组
```

### 2.3 文件权限详解

```bash
$ ls -la /etc/passwd
-rw-r--r--. 1 root root 2341 Jan  6 10:00 /etc/passwd
```

权限位解读：

```
-  r w -  r - -  r - -
|  |_____| |_____| |_____|
|    属主    属组    其他人
|
└─ 文件类型：- 普通文件，d 目录，l 链接，c 字符设备，b 块设备
```

| 权限 | 字母 | 数字 | 对文件含义 | 对目录含义 |
|------|------|------|-----------|-----------|
| 读 | r | 4 | 查看文件内容 | 列出目录内容（ls） |
| 写 | w | 2 | 修改文件内容 | 在目录中创建/删除文件 |
| 执行 | x | 1 | 运行文件 | 进入目录（cd） |

```bash
# 修改权限
chmod 755 script.sh           # 数字方式：rwxr-xr-x
chmod u+x script.sh           # 符号方式：给属主加执行权限
chmod g-w file.txt            # 给属组去掉写权限
chmod o=r file.txt            # 设置其他人权限为只读
chmod -R 755 /opt/app         # 递归修改

# 修改属主/属组
chown alice:developers file.txt    # 同时修改属主和属组
chown -R alice:developers /opt/    # 递归修改
chgrp developers file.txt          # 仅修改属组

# 特殊权限
chmod u+s /usr/bin/passwd     # SUID（4）— 以文件属主身份执行
chmod g+s /opt/shared/        # SGID（2）— 目录中创建的文件继承目录的组
chmod +t /tmp/                # Sticky bit（1）— 目录中只有文件属主能删除自己的文件

# 数字方式组合
chmod 4755 file    # SUID + rwxr-xr-x
chmod 2775 dir     # SGID + rwxrwxr-x
chmod 1777 dir     # Sticky + rwxrwxrwx
```

> **SGID 在目录中的实际应用**：团队共享目录设置 SGID，所有人创建的文件都自动属于同一个组。
> ```bash
> mkdir /opt/shared
> chgrp developers /opt/shared
> chmod 2775 /opt/shared    # SGID + 组可写
> ```

### 2.4 ACL 访问控制列表

传统权限只能设置属主、属组、其他人三类。当需要给特定用户单独设置权限时，使用 **ACL**（Access Control List）。

```bash
# 查看 ACL
getfacl /opt/shared/report.txt

# 输出示例：
# file: report.txt
# owner: alice
# group: developers
# user::rw-
# user:bob:r--              ← bob 只有读权限
# group::rw-
# mask::rw-
# other::r--

# 设置 ACL
setfacl -m u:bob:rw file.txt         # 给用户 bob 设置 rw 权限
setfacl -m g:ops:r-x /opt/scripts/   # 给 ops 组设置 r-x 权限
setfacl -m u:bob:rwx /opt/shared/    # 给 bob 在目录上的权限

# 设置默认 ACL（目录中新建的文件/目录继承此 ACL）
setfacl -d -m u:bob:rwx /opt/shared/     # 新文件继承 bob:rwx
setfacl -d -m g:developers:rwx /opt/shared/

# 删除 ACL
setfacl -x u:bob file.txt           # 删除 bob 的 ACL 条目
setfacl -b file.txt                 # 删除所有 ACL

# 批量设置
setfacl -m u:bob:rw,u:charlie:r,oops:r-x file.txt
```

> **注意**：ACL 在 `ls -l` 中表现为权限末尾多一个 `+` 号：
> ```
> -rw-rwxr--+ 1 alice developers  1234 Jan  6 10:00 report.txt
>           ^
>           表示有 ACL 条目
> ```

### 2.5 sudo 与 sudoers 配置

`sudo`（super user do）允许普通用户以其他用户（通常是 root）身份执行命令。

```bash
# 基本用法
sudo systemctl restart nginx       # 以 root 身份执行
sudo -u alice cat /home/alice/secret.txt   # 以 alice 身份执行
sudo -i                            # 切换到 root 的登录 Shell
sudo -l                            # 查看当前用户的 sudo 权限
```

**sudoers 配置**（`/etc/sudoers`）：

```bash
# 编辑方式：必须使用 visudo（语法检查，防止配置错误导致 sudo 不可用）
visudo                           # 编辑 /etc/sudoers
visudo -f /etc/sudoers.d/myapp   # 编辑独立配置文件（推荐！）
```

sudoers 规则格式：

```
# 用户/组   主机=(可切换的用户)  可执行的命令
alice       ALL=(ALL)           ALL              # alice 可以在任何主机以任何用户执行任何命令
%wheel      ALL=(ALL)           ALL              # wheel 组所有成员
bob         ALL=(root)          /usr/bin/systemctl restart nginx, /usr/bin/journalctl   # bob 只能重启 nginx 和查看日志
%developers ALL=(appuser)       /opt/myapp/bin/*  # developers 组可以以 appuser 身份执行 myapp 下的命令
```

**推荐做法**：在 `/etc/sudoers.d/` 下创建独立文件，而非直接编辑 `/etc/sudoers`。

```bash
# 创建独立配置文件
cat > /etc/sudoers.d/deploy << 'EOF'
# 部署用户权限
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart myapp, /usr/bin/systemctl status myapp
deploy ALL=(root) NOPASSWD: /usr/bin/journalctl -u myapp

# 运维组
%ops ALL=(ALL) ALL
EOF

# 设置正确权限（必须是 0440）
chmod 0440 /etc/sudoers.d/deploy

# 验证语法
visudo -c -f /etc/sudoers.d/deploy
```

> **NOPASSWD** 选项让用户执行指定命令时不需要输入密码，常用于自动化场景（CI/CD 部署用户）。

### 2.6 PAM 基础

**PAM**（Pluggable Authentication Modules，可插拔认证模块）是 Linux 的认证框架。它将认证逻辑从应用程序中解耦，通过配置文件组合不同的认证方式。

PAM 配置文件位于 `/etc/pam.d/`，每个服务一个文件：

```bash
$ ls /etc/pam.d/
sshd    sudo    system-auth    password-auth    login    crond ...
```

查看 sshd 的 PAM 配置：

```bash
$ cat /etc/pam.d/sshd
#%PAM-1.0
auth       substack     password-auth       # 认证阶段：调用 password-auth
auth       include      postlogin            # 登录后处理
account    required     pam_nologin.so       # 账户检查：/etc/nologin 存在则拒绝
account    include      password-auth
password   include      password-auth
session    include      postlogin
session    required     pam_selinux.so close
session    required     pam_selinux.so open env_params
session    required     pam_loginuid.so
session    include      password-auth
```

PAM 的四个管理阶段（management groups）：

| 阶段 | 说明 | 常见模块 |
|------|------|---------|
| `auth` | 身份验证（密码、密钥等） | `pam_unix.so`, `pam_ssh_key.so` |
| `account` | 账户有效性检查（过期、时间等） | `pam_unix.so`, `pam_access.so` |
| `password` | 密码修改策略 | `pam_cracklib.so`, `pam_unix.so` |
| `session` | 会话管理（环境、限制等） | `pam_limits.so`, `pam_systemd.so` |

控制标志（control flags）：

| 标志 | 说明 |
|------|------|
| `required` | 必须成功，失败则最终返回失败，但继续执行后续模块 |
| `requisite` | 必须成功，失败则立即返回失败 |
| `sufficient` | 成功则立即返回成功，失败则继续 |
| `optional` | 结果不影响最终判定 |
| `include` | 包含另一个配置文件 |
| `substack` | 包含另一个配置文件，但其中的返回码不影响当前栈 |

**实际应用**：通过 `pam_limits.so` 限制用户资源。

```bash
# /etc/security/limits.conf
# 格式：域  类型  项目  值
*       soft    nofile    65536      # 所有用户软限制：最大打开文件数
*       hard    nofile    65536      # 硬限制
root    soft    nofile    131072
@ops    hard    nproc     200        # ops 组最大进程数
alice   hard    maxlogins 3          # alice 最多同时登录 3 次
```

---

## 3. 存储管理

### 3.1 磁盘与分区基础

在 Linux 中，一切皆文件，磁盘设备也是文件：

```bash
# 查看磁盘设备
lsblk                       # 以树形结构查看块设备
lsblk -f                    # 显示文件系统信息

# 输出示例：
# NAME    FSTYPE   LABEL  UUID                                 MOUNTPOINT
# vda
# ├─vda1  ext4            1234-abcd                            /boot
# └─vda2  LVM2_member     ABCD-1234
#   ├─cl-root  xfs              xxxx-xxxx                      /
#   └─cl-swap  swap             yyyy-yyyy                      [SWAP]

# 查看磁盘信息
fdisk -l                    # 列出所有磁盘和分区
cat /proc/partitions        # 内核识别的分区

# 设备命名规则
# /dev/sda   — 第一块 SCSI/SATA 磁盘
# /dev/sdb   — 第二块 SCSI/SATA 磁盘
# /dev/vda   — 第一块 virtio 磁盘（虚拟机/云环境常见）
# /dev/nvme0n1 — NVMe 固态硬盘
# 分区编号：/dev/sda1, /dev/sda2, ...
```

### 3.2 fdisk 分区操作

> **警告**：在生产环境操作磁盘前，务必备份数据！以下操作会清除分区上的所有数据。

```bash
# 对 /dev/vdb 进行分区
fdisk /dev/vdb

# 进入交互式界面：
# Command (m for help):
#   n  — 新建分区
#   d  — 删除分区
#   p  — 打印分区表
#   t  — 修改分区类型
#   w  — 写入并退出
#   q  — 不保存退出

# 示例：创建一个主分区，使用全部空间
Command (m for help): n        # 新建分区
Partition type:
   p   primary (0 primary, 0 extended, 4 free)
   e   extended (container for logical partitions)
Select (default p): p           # 主分区
Partition number (1-4, default 1): 1
First sector (2048-41943039, default 2048):    # 直接回车用默认值
Last sector, +sectors or +size{K,M,G}:          # 直接回车用全部空间

Command (m for help): p        # 查看分区表
# Device Boot Start      End  Sectors Size Id Type
# /dev/vdb1       2048 41943039 41940992  20G 83 Linux

Command (m for help): w        # 写入保存

# 通知内核重新读取分区表
partprobe /dev/vdb
# 或者
partx -u /dev/vdb
```

> **阿里云 ECS 注意**：ECS 数据盘需要在控制台"挂载"后，在系统内分区和格式化。新购云盘默认为空盘。

### 3.3 文件系统 mkfs

分区后需要创建文件系统（format）：

```bash
# 常用文件系统类型
# ext4  — 成熟稳定，CentOS/Ubuntu 默认
# xfs   — 高性能，适合大文件，CentOS 7+ 默认
# swap  — 交换分区

# 创建文件系统
mkfs.ext4 /dev/vdb1              # 创建 ext4
mkfs.xfs /dev/vdb1               # 创建 xfs
mkswap /dev/vdb2                 # 创建 swap 分区

# 查看文件系统信息
blkid /dev/vdb1                  # UUID 和类型
file -s /dev/vdb1                # 文件系统类型
dumpe2fs -h /dev/vdb1            # ext4 详细信息
xfs_info /dev/vdb1               # xfs 详细信息
```

**文件系统选择建议**：

| 场景 | 推荐 | 原因 |
|------|------|------|
| 通用服务器 | ext4 | 成熟、工具丰富、支持在线扩容 |
| 大文件存储 | xfs | 并行 I/O、大文件性能好 |
| 数据库 | xfs 或 ext4 | 看具体数据库要求 |
| 内存不足 | 加 swap | 防止 OOM（但性能差） |

### 3.4 挂载 mount 与 fstab

```bash
# 临时挂载
mount /dev/vdb1 /data                    # 挂载到 /data
mount -t xfs /dev/vdb1 /data             # 指定文件系统类型
mount -o rw,noatime /dev/vdb1 /data      # 指定挂载选项

# 查看挂载信息
df -hT                                   # 查看已挂载文件系统的空间和类型
mount | column -t                        # 查看所有挂载点
findmnt /data                            # 查看特定挂载点

# 卸载
umount /data                             # 卸载（需要先 cd 出该目录）
umount -l /data                          # 懒卸载（有进程占用时）

# 永久挂载：编辑 /etc/fstab
# 格式：设备  挂载点  类型  选项  dump  fsck顺序
# 推荐使用 UUID 而非设备名（设备名可能变化）
```

**`/etc/fstab` 示例**：

```
# /etc/fstab
# 设备                          挂载点    类型   选项              dump  fsck
UUID=1234-abcd                  /         xfs    defaults          0     0
UUID=5678-efgh                  /boot     ext4   defaults          0     2
UUID=ABCD-1234                  /data     xfs    defaults,noatime  0     2
/dev/mapper/cl-swap             swap      swap   defaults          0     0
```

常用挂载选项：

| 选项 | 说明 |
|------|------|
| `defaults` | rw,suid,dev,exec,auto,nouser,async |
| `noatime` | 不更新访问时间（提升性能） |
| `nodiratime` | 不更新目录访问时间 |
| `noexec` | 禁止执行文件（安全加固） |
| `nosuid` | 忽略 SUID 位 |
| `ro` | 只读挂载 |
| `rw` | 读写挂载 |
| `_netdev` | 需要网络（NFS 等网络文件系统用） |

> **重要**：修改 fstab 后，用 `mount -a` 测试，确认无语法错误。fstab 写错可能导致系统无法启动！

### 3.5 LVM 逻辑卷管理

**LVM**（Logical Volume Manager）在物理磁盘和文件系统之间增加一层抽象，实现灵活的存储空间管理。

```
核心概念：
  PV (Physical Volume)  — 物理卷（磁盘或分区）
  VG (Volume Group)     — 卷组（PV 的池子）
  LV (Logical Volume)   — 逻辑卷（从 VG 中划分，类似分区）

  ┌─────────────── VG: data-vg (100G) ───────────────┐
  │                                                    │
  │  ┌─── LV: data-lv (40G) ──┐  ┌── LV: backup-lv (30G) ──┐  剩余 30G │
  │  │  格式化为 xfs           │  │  格式化为 ext4           │           │
  │  │  挂载到 /data           │  │  挂载到 /backup          │           │
  │  └─────────────────────────┘  └─────────────────────────┘           │
  │                                                                    │
  │  PV: /dev/vdb1 (50G)  +  PV: /dev/vdc1 (50G)                      │
  └────────────────────────────────────────────────────────────────────┘
```

```bash
# ===== 1. 创建 PV =====
pvcreate /dev/vdb1 /dev/vdc1         # 将分区初始化为物理卷
pvs                                   # 查看 PV
pvdisplay                             # 详细信息

# ===== 2. 创建 VG =====
vgcreate data-vg /dev/vdb1 /dev/vdc1  # 创建卷组
vgs                                   # 查看 VG
vgdisplay                             # 详细信息

# 扩展 VG（添加新的 PV）
pvcreate /dev/vdd1
vgextend data-vg /dev/vdd1

# ===== 3. 创建 LV =====
lvcreate -L 40G -n data-lv data-vg    # 创建 40G 的逻辑卷
lvcreate -l 100%FREE -n backup-lv data-vg  # 使用全部剩余空间

# 按 PE（Physical Extent）创建
lvcreate -l 1000 -n data-lv data-vg   # 1000 个 PE

lvs                                   # 查看 LV
lvdisplay                             # 详细信息

# ===== 4. 格式化并挂载 =====
mkfs.xfs /dev/data-vg/data-lv
mkdir -p /data
mount /dev/data-vg/data-lv /data

# 写入 fstab
echo '/dev/data-vg/data-lv  /data  xfs  defaults  0  0' >> /etc/fstab

# ===== 5. 扩展 LV（在线扩容，无需卸载！） =====
# 扩展 LV 大小
lvextend -L +10G /dev/data-vg/data-lv     # 增加 10G
lvextend -L 60G /dev/data-vg/data-lv      # 扩展到 60G
lvextend -l +100%FREE /dev/data-vg/data-lv # 使用全部剩余空间

# 扩展文件系统
xfs_growfs /data                           # xfs 文件系统
resize2fs /dev/data-vg/data-lv             # ext4 文件系统

# 一步完成扩展 LV + 文件系统
lvextend -L +10G -r /dev/data-vg/data-lv   # -r 自动扩展文件系统

# ===== 6. 缩减 LV（仅 ext4 支持！xfs 不支持缩减！） =====
umount /data
e2fsck -f /dev/data-vg/data-lv
resize2fs /dev/data-vg/data-lv 30G
lvreduce -L 30G /dev/data-vg/data-lv
mount /data
```

> **LVM 快照**：
> ```bash
> # 创建快照（用于备份）
> lvcreate -L 5G -s -n data-snap /dev/data-vg/data-lv
>
> # 挂载快照
> mount /dev/data-vg/data-snap /mnt/snap -o ro
>
> # 删除快照
> lvremove /dev/data-vg/data-snap
> ```

---

## 4. 进程管理与性能排查

### 4.1 进程概念与查看

Linux 中每个进程都有唯一的 **PID**（Process ID），进程间存在父子关系。

```bash
# 查看进程树
pstree                          # 树形显示所有进程
pstree -p                       # 同时显示 PID
pstree alice                    # 只显示某用户的进程树

# ps 命令（进程快照）
ps aux                          # 查看所有进程（BSD 风格）
ps -ef                          # 查看所有进程（System V 风格）
ps aux --sort=-%mem             # 按内存使用降序排列
ps aux --sort=-%cpu             # 按 CPU 使用降序排列
ps -u alice -o pid,pcpu,pmem,cmd  # 查看 alice 的进程，指定输出列

# 常用 ps 组合
ps aux | grep nginx             # 查找 nginx 进程
ps -eo pid,ppid,user,%cpu,%mem,cmd --sort=-%cpu | head -20  # CPU 前 20

# 查看进程详细信息
ls -l /proc/1234/               # 进程在 /proc 下的信息
cat /proc/1234/status           # 进程状态详情
cat /proc/1234/cmdline          # 完整命令行
ls -l /proc/1234/fd/            # 进程打开的文件描述符
ls -l /proc/1234/cwd            # 进程工作目录
```

### 4.2 top 与 htop 详解

`top` 是系统自带的实时进程监控工具：

```
top - 14:30:00 up 30 days,  2:15,  2 users,  load average: 0.50, 0.35, 0.28
Tasks: 120 total,   2 running, 118 sleeping,   0 stopped,   0 zombie
%Cpu(s): 15.0 us,  5.0 sy,  0.0 ni, 78.0 id,  1.0 wa,  0.0 hi,  1.0 si,  0.0 st
MiB Mem :   3844.0 total,   1200.0 free,   1800.0 used,    844.0 buff/cache
MiB Swap:   2048.0 total,   2048.0 free,      0.0 used.   1800.0 avail Mem

  PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND
 1234 nginx     20   0  150000  50000  10000 S  15.0  1.3   5:30.00 nginx
 5678 mysql     20   0 1200000 400000  80000 S  10.0 10.4  30:00.00 mysqld
```

关键指标解读：

| 指标 | 说明 | 正常范围 |
|------|------|---------|
| **load average** | 1/5/15 分钟平均负载 | < CPU 核数 |
| **us** (user) | 用户空间 CPU 时间 | 通常 < 70% |
| **sy** (system) | 内核空间 CPU 时间 | 通常 < 30% |
| **wa** (iowait) | 等待 I/O 的 CPU 时间 | < 10% |
| **st** (steal) | 被宿主机偷走的 CPU（虚拟机） | < 5% |
| **ni** (nice) | 被调整优先级的进程 CPU 时间 | — |
| **id** (idle) | 空闲 CPU | > 20% |

top 交互命令（运行时按）：

| 按键 | 功能 |
|------|------|
| `P` | 按 CPU 排序 |
| `M` | 按内存排序 |
| `T` | 按时间排序 |
| `k` | 输入 PID 杀死进程 |
| `r` | 修改进程 nice 值 |
| `1` | 显示每个 CPU 核的使用率 |
| `c` | 显示完整命令行 |
| `u` | 按用户过滤 |
| `q` | 退出 |

**htop** 是 top 的增强版（需安装）：

```bash
# 安装
yum install -y htop        # CentOS/RHEL
apt install -y htop         # Ubuntu/Debian

# 使用
htop
# 优势：彩色显示、支持鼠标、树形视图、更直观的界面
# F1=帮助 F2=设置 F3=搜索 F4=过滤 F5=树形 F6=排序 F9=Kill F10=退出
```

### 4.3 vmstat 与 iostat

**vmstat** — 虚拟内存统计：

```bash
vmstat 1 5                   # 每秒刷新，共 5 次

# 输出示例（关键列）：
#  r  b   swpd   free   buff  cache   si   so    bi    bo   in   cs us sy id wa
#  2  0      0 500000  50000 300000    0    0   100   200  500  800 15  5 78  2

# 关键列解读：
# r    — 运行队列中的进程数（> CPU 核数说明 CPU 繁忙）
# b    — 阻塞在 I/O 上的进程数（> 2 说明 I/O 瓶颈）
# si/so — swap in/out（> 0 说明内存不足）
# bi/bo — 块设备读写（磁盘 I/O 指标）
# us/sy/id/wa — CPU 使用分布（同 top）
```

**iostat** — I/O 统计（属于 sysstat 包）：

```bash
# 安装
yum install -y sysstat

# 使用
iostat -xz 1 5               # 每秒刷新，显示扩展信息，共 5 次

# 输出示例：
# Device   r/s    w/s   rkB/s   wkB/s  rrqm/s  wrqm/s  %util  await  r_await  w_await
# vda     10.0   20.0  200.0   400.0    2.0     5.0    15.0   5.0    3.0      6.0

# 关键指标：
# r/s, w/s    — 每秒读/写次数（IOPS）
# rkB/s, wkB/s — 每秒读/写数据量
# %util       — 设备利用率（> 80% 说明磁盘繁忙）
# await       — I/O 平均等待时间（ms）（> 10ms 可能有瓶颈）
```

### 4.4 进程控制：kill, nice, renice

```bash
# ===== kill 发送信号 =====
kill -l                        # 列出所有信号
kill PID                       # 发送 SIGTERM（15）— 优雅终止
kill -9 PID                    # 发送 SIGKILL（9）— 强制终止（无法被捕获）
kill -HUP PID                  # 发送 SIGHUP（1）— 重新加载配置
kill -USR1 PID                 # 发送自定义信号

# 常用信号：
# SIGTERM (15) — 优雅终止（进程可捕获并清理资源）
# SIGKILL (9)  — 强制终止（无法被捕获，最后手段）
# SIGHUP (1)   — 重新加载配置
# SIGINT (2)   — Ctrl+C
# SIGSTOP (19) — 暂停进程
# SIGCONT (18) — 继续被暂停的进程

# 按名称杀进程
killall nginx                  # 杀死所有名为 nginx 的进程
pkill -f "python app.py"      # 按命令行模式匹配杀死
pkill -u alice                 # 杀死 alice 的所有进程

# ===== 优先级控制 =====
# nice 值范围：-20（最高优先级）到 19（最低优先级），默认 0
# 只有 root 可以设置负值（更高优先级）

# 以指定优先级启动
nice -n 10 ./heavy-task.sh     # 以 nice=10 启动（较低优先级）
nice -n -5 ./important.sh      # 以 nice=-5 启动（较高优先级，需 root）

# 修改已运行进程的优先级
renice -n 5 -p 1234            # 将 PID 1234 的 nice 值改为 5
renice +5 -p 1234              # 将 PID 1234 的 nice 值增加 5
```

### 4.5 性能排查实战思路

遇到服务器性能问题时，按以下思路排查：

```
性能排查流程图：

  服务器报警/响应慢
       │
       ├─→ top 看整体
       │    ├─ load average 高？
       │    │    ├─ us 高 → CPU 密集型 → ps aux --sort=-%cpu → 找到进程
       │    │    ├─ sy 高 → 内核态开销大 → 检查系统调用、锁竞争
       │    │    ├─ wa 高 → I/O 等待 → iostat -xz → 检查磁盘
       │    │    └─ 进程 r 多 → CPU 不够 → 扩容或优化
       │    │
       │    ├─ 内存不足？
       │    │    ├─ free 很少、buff/cache 也低
       │    │    ├─ si/so > 0 → 正在使用 swap → 加内存或优化
       │    │    └─ ps aux --sort=-%mem → 找到内存大户
       │    │
       │    └─ 僵尸进程？
       │         └─ 状态为 Z → 父进程未回收 → 检查父进程
       │
       ├─→ df -h 看磁盘空间
       │    └─ 满了 → du -sh /* | sort -rh | head → 找大文件
       │
       ├─→ iostat -xz 看磁盘 I/O
       │    └─ %util > 80% 或 await > 10ms → I/O 瓶颈
       │
       └─→ 网络
            └─ ss -antp → 连接数、状态
```

**常用排查命令速查**：

```bash
# CPU
top                             # 实时 CPU 使用
mpstat -P ALL 1                 # 每个 CPU 核的使用率（需 sysstat）
pidstat -u 1 5                  # 每个进程的 CPU 使用

# 内存
free -h                         # 内存使用概况
vmstat 1 5                      # 虚拟内存统计
pidstat -r 1 5                  # 每个进程的内存使用

# 磁盘 I/O
iostat -xz 1                    # 磁盘 I/O 统计
iotop                            # 按进程显示 I/O（需安装）

# 网络
ss -antp                        # 查看 TCP 连接
iftop                            # 实时网络流量
nethogs                          # 按进程显示网络使用

# 综合
dstat -cdngy 1                  # 综合监控（CPU/磁盘/网络/系统）
sar -u 1 5                      # 历史 CPU 数据（需 sysstat 开启 sadc）
```

---

## 5. 日志系统

### 5.1 /var/log 目录结构

Linux 系统日志集中在 `/var/log/` 下：

```bash
/var/log/
├── messages          # 系统常规日志（非 debug 非 debug）
├── secure            # 认证相关日志（SSH 登录、sudo 等）
├── cron              # 定时任务日志
├── boot.log          # 启动日志
├── dmesg             # 内核环形缓冲区日志
├── yum.log           # yum 包管理日志
├── nginx/            # Nginx 日志
│   ├── access.log    # 访问日志
│   └── error.log     # 错误日志
├── mysql/            # MySQL 日志
├── audit/            # 审计日志
│   └── audit.log     # 安全审计（SELinux、系统调用等）
├── journal/          # systemd journal 二进制日志
└── wtmp              # 用户登录记录（二进制，用 last 查看）
```

```bash
# 查看日志的常用命令
tail -f /var/log/messages              # 实时跟踪日志
tail -100 /var/log/secure              # 查看最后 100 行
less /var/log/messages                 # 分页查看（支持搜索 /）
last                                   # 查看登录记录（读取 /var/log/wtmp）
lastb                                  # 查看失败登录尝试（/var/log/btmp）
```

### 5.2 journald 与 journalctl

systemd 的 journald 收集和管理系统日志，日志以二进制格式存储在 `/var/log/journal/`。

```bash
# journalctl 核心用法
journalctl                             # 查看全部日志（分页）
journalctl -r                          # 倒序显示（最新在前）
journalctl -f                          # 实时跟踪（类似 tail -f）
journalctl --since "1 hour ago"        # 最近 1 小时
journalctl --since "2025-01-06 10:00" --until "2025-01-06 12:00"   # 时间范围
journalctl -u nginx                    # 指定服务的日志
journalctl -u nginx -f                 # 实时跟踪 nginx 日志
journalctl -u nginx --since today      # nginx 今天的日志
journalctl -p err                      # 仅显示错误级别及以上
journalctl -p err -u nginx             # nginx 的错误日志
journalctl -k                          # 内核日志（等同 dmesg）
journalctl -k --since "5 min ago"      # 最近 5 分钟内核日志
journalctl _PID=1234                   # 指定 PID 的日志
journalctl _COMM=nginx                 # 指定进程名的日志
journalctl --disk-usage                # 日志占用磁盘空间
journalctl --vacuum-size=500M          # 限制日志大小为 500M
journalctl --vacuum-time=7d            # 只保留 7 天日志

# 查看日志级别（优先级从低到高）
# 0: emerg     — 系统不可用
# 1: alert     — 必须立即处理
# 2: crit      — 严重
# 3: err       — 错误
# 4: warning   — 警告
# 5: notice    — 通知
# 6: info      — 信息
# 7: debug     — 调试
```

**journald 配置**（`/etc/systemd/journald.conf`）：

```ini
[Journal]
Storage=persistent               # 持久化存储到 /var/log/journal/
                                 # volatile = 仅内存，重启丢失
                                 # auto = 有 /var/log/journal/ 则持久化
SystemMaxUse=1G                  # 日志最大占用空间
SystemKeepFree=2G                # 至少保留的磁盘空间
MaxRetentionSec=30day            # 日志保留时间
ForwardToSyslog=yes              # 同时转发给 rsyslog
Compress=yes                     # 压缩日志
```

修改后重启 journald：

```bash
systemctl restart systemd-journald
```

### 5.3 rsyslog 基础

**rsyslog** 是传统的日志守护进程，许多应用仍然通过 syslog 协议发送日志。

rsyslog 配置文件 `/etc/rsyslog.conf`：

```
# 规则格式：设施.优先级  动作（日志文件）
# 设施（facility）：kern, user, mail, daemon, auth, syslog, cron, local0-local7...
# 优先级（priority）：debug, info, notice, warning, err, crit, alert, emerg

*.info;mail.none;authpriv.none;cron.none    /var/log/messages    # 常规日志
authpriv.*                                  /var/log/secure      # 认证日志
cron.*                                      /var/log/cron        # 定时任务
*.emerg                                     :omusrmsg:*           # 紧急消息广播给所有用户
```

自定义应用日志到 rsyslog：

```bash
# 应用使用 logger 命令发送日志到 rsyslog
logger "This is a test message"
logger -p local0.info "MyApp started"        # 指定设施和级别
logger -t myapp "Application error"           # 指定 tag

# 在 rsyslog 中接收自定义日志
# /etc/rsyslog.d/myapp.conf
local0.*    /var/log/myapp.log
```

### 5.4 logrotate 日志轮转

日志文件会不断增长，**logrotate** 自动轮转、压缩和清理旧日志。

logrotate 由 cron 或 systemd timer 每天执行一次：

```bash
# 查看 logrotate 状态
systemctl status logrotate.timer     # 查看 timer
journalctl -u logrotate              # 查看执行日志

# 手动执行（调试用）
logrotate -d /etc/logrotate.d/myapp  # dry-run 模式（不实际操作，显示会做什么）
logrotate -f /etc/logrotate.d/myapp  # 强制执行
```

**logrotate 配置示例**：

```
# /etc/logrotate.d/myapp
/var/log/myapp/*.log {
    daily                   # 每天轮转
    rotate 30               # 保留 30 个历史文件
    missingok               # 文件不存在不报错
    notifempty              # 空文件不轮转
    compress                # 压缩旧日志（gzip）
    delaycompress           # 延迟一次压缩（上一个文件保持未压缩）
    dateext                 # 用日期命名（而非 .1, .2）
    dateformat -%Y%m%d      # 日期格式
    create 0640 appuser appgroup   # 新建文件的权限和属主
    sharedscripts           # 所有文件轮转后只执行一次脚本
    postrotate
        # 轮转后通知应用重新打开日志文件
        /bin/kill -USR1 `cat /var/run/myapp.pid 2>/dev/null` 2>/dev/null || true
    endscript
}
```

**Nginx 的 logrotate 配置**（实际案例）：

```
# /etc/logrotate.d/nginx
/var/log/nginx/*.log {
    daily
    rotate 14
    missingok
    notifempty
    compress
    delaycompress
    dateext
    sharedscripts
    postrotate
        # 发送 USR1 信号让 nginx 重新打开日志文件
        [ -f /var/run/nginx.pid ] && kill -USR1 $(cat /var/run/nginx.pid)
    endscript
}
```

> **重要**：日志轮转后，正在写日志的进程不会自动切换到新文件。需要通过 `postrotate` 脚本发送信号（如 SIGHUP、USR1）通知进程重新打开日志文件。

---

## 6. 阿里云集成

### 6.1 ECS 实例创建

**ECS**（Elastic Compute Service）是阿里云的云服务器，等同于 AWS EC2。

创建 ECS 的关键参数：

| 参数 | 说明 | 学习建议 |
|------|------|---------|
| 地域（Region） | 数据中心位置 | 选离你近的（如华东1-杭州） |
| 实例规格 | CPU/内存 | 学习用：ecs.t6-c1m1.large（2C2G） |
| 镜像 | 操作系统 | Alibaba Cloud Linux 3（免费）或 CentOS 7 |
| 存储 | 系统盘/数据盘 | 系统盘 40G ESSD 足够 |
| 网络 | VPC/交换机 | 创建专有网络 |
| 安全组 | 防火墙规则 | 开放 22(SSH), 80(HTTP), 443(HTTPS) |
| 登录凭证 | 密码或 SSH 密钥 | 推荐 SSH 密钥对 |

**控制台创建步骤**：

1. 登录 [ECS 控制台](https://ecs.console.aliyun.com/)
2. 点击"创建实例"
3. 选择"按量付费"（学习用，用完释放）
4. 选择地域、实例规格、镜像
5. 配置网络和安全组
6. 设置 SSH 密钥对或密码
7. 确认订单，创建

**使用 aliyun CLI 创建**（高级）：

```bash
# 安装 aliyun CLI（参考 scripts/setup-aliyun-cli.sh）
# 配置认证信息
aliyun configure

# 创建 ECS 实例
aliyun ecs CreateInstance \
  --RegionId cn-hangzhou \
  --InstanceType ecs.t6-c1m1.large \
  --ImageName "Alibaba Cloud Linux 3" \
  --SecurityGroupId sg-xxxxx \
  --VSwitchId vsw-xxxxx \
  --InstanceName "devops-learner" \
  --InternetMaxBandwidthOut 5 \
  --KeyPairName my-keypair

# 启动实例
aliyun ecs StartInstance --InstanceId i-xxxxx

# 获取公网 IP
aliyun ecs DescribeInstances --InstanceIds '["i-xxxxx"]' \
  --output cols=PublicIpAddress
```

### 6.2 SSH 密钥对配置

SSH 密钥对是比密码更安全的登录方式。

```bash
# ===== 本地生成密钥对 =====
ssh-keygen -t ed25519 -C "alice@devops-learner"
# 或 RSA（兼容性更好）
ssh-keygen -t rsa -b 4096 -C "alice@devops-learner"

# 生成的文件：
# ~/.ssh/id_ed25519       — 私钥（绝对不能泄露！）
# ~/.ssh/id_ed25519.pub   — 公钥（放到服务器上）

# ===== 方式一：通过阿里云控制台上传公钥 =====
# 1. ECS 控制台 → 网络与安全 → 密钥对
# 2. 创建密钥对 → 导入已有公钥
# 3. 创建 ECS 时选择该密钥对

# ===== 方式二：手动复制公钥到服务器 =====
ssh-copy-id -i ~/.ssh/id_ed25519.pub root@<ECS公网IP>

# 手动方式：
cat ~/.ssh/id_ed25519.pub | ssh root@<ECS公网IP> \
  "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"

# ===== SSH 配置优化 =====
# ~/.ssh/config（本地配置）
cat >> ~/.ssh/config << 'EOF'
Host ecs-dev
    HostName <ECS公网IP>
    User root
    Port 22
    IdentityFile ~/.ssh/id_ed25519
    ServerAliveInterval 60
    ServerAliveCountMax 3
EOF

# 之后可以直接
ssh ecs-dev
```

**SSH 安全加固**（服务器端 `/etc/ssh/sshd_config`）：

```bash
# 禁用密码登录（只允许密钥）
PasswordAuthentication no

# 禁用 root 直接登录（先创建普通用户并配置 sudo）
PermitRootLogin no

# 限制登录用户
AllowUsers alice bob

# 修改默认端口（减少扫描）
Port 2222

# 重启 sshd 生效
systemctl restart sshd
```

> **注意**：修改 sshd_config 前，保持一个已连接的 SSH 会话，用新会话测试。防止配置错误导致无法登录。

### 6.3 安全组规则

**安全组**（Security Group）是阿里云的虚拟防火墙，控制 ECS 实例的入站和出站流量。

**安全组规则要素**：

| 要素 | 说明 |
|------|------|
| 方向 | 入方向（Ingress）/ 出方向（Egress） |
| 授权策略 | 允许 / 拒绝 |
| 协议类型 | TCP / UDP / ICMP / 全部 |
| 端口范围 | 如 22/22, 80/80, 1000/2000 |
| 授权对象 | 来源 IP（0.0.0.0/0 表示所有） |
| 优先级 | 1-100（数字越小优先级越高） |

**学习环境的推荐安全组规则**：

| 方向 | 协议 | 端口 | 授权对象 | 说明 |
|------|------|------|---------|------|
| 入 | TCP | 22 | 你的 IP/32 | SSH 登录（限制为你的 IP） |
| 入 | TCP | 80 | 0.0.0.0/0 | HTTP |
| 入 | TCP | 443 | 0.0.0.0/0 | HTTPS |
| 入 | TCP | 3000 | 你的 IP/32 | Grafana（仅自己访问） |
| 入 | TCP | 9090 | 你的 IP/32 | Prometheus（仅自己访问） |
| 出 | 全部 | 全部 | 0.0.0.0/0 | 允许所有出站 |

> **安全最佳实践**：
> - SSH 端口不要对 0.0.0.0/0 开放，限制为你的 IP
> - 数据库端口（3306, 5432, 6379）绝不对外开放
> - 使用安全组而非在系统内开 iptables 做第一道防线（阿里云推荐）

```bash
# 使用 aliyun CLI 配置安全组
# 添加 SSH 规则（限制为你的 IP）
aliyun ecs AuthorizeSecurityGroup \
  --SecurityGroupId sg-xxxxx \
  --IpProtocol tcp \
  --PortRange 22/22 \
  --SourceCidrIp 1.2.3.4/32 \
  --Description "SSH from my IP"

# 添加 HTTP 规则
aliyun ecs AuthorizeSecurityGroup \
  --SecurityGroupId sg-xxxxx \
  --IpProtocol tcp \
  --PortRange 80/80 \
  --SourceCidrIp 0.0.0.0/0 \
  --Description "HTTP"
```

---

## 7. 动手实验

### Lab 1: 配置 LAMP 环境

**目标**：在 ECS 上搭建 LAMP（Linux + Apache + MySQL + PHP）环境。

**前置条件**：已创建 ECS 实例并通过 SSH 登录。

```bash
# ===== 1. 系统更新 =====
yum update -y                        # CentOS/Alibaba Cloud Linux
# 或 apt update && apt upgrade -y    # Ubuntu

# ===== 2. 安装 Apache (httpd) =====
yum install -y httpd

# 启动并设置开机自启
systemctl enable --now httpd

# 验证
systemctl status httpd
curl http://localhost               # 应看到 Apache 测试页面

# ===== 3. 安装 MySQL =====
yum install -y mysql-server

systemctl enable --now mysqld

# 设置 root 密码
mysql_secure_installation

# 验证
mysql -u root -p -e "SELECT VERSION();"

# ===== 4. 安装 PHP =====
yum install -y php php-mysqlnd php-fpm

# 查看 PHP 版本
php -v

# ===== 5. 测试 PHP 解析 =====
cat > /var/www/html/info.php << 'EOF'
<?php
phpinfo();
?>
EOF

# 重启 Apache
systemctl restart httpd

# 在浏览器访问 http://<ECS公网IP>/info.php
# 应看到 PHP 信息页面

# ===== 6. 设置目录权限 =====
chown -R apache:apache /var/www/html
chmod 755 /var/www/html

# ===== 7. 配置防火墙 =====
# 如果使用 firewalld
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
firewall-cmd --reload
firewall-cmd --list-all

# 别忘了在阿里云安全组中也开放 80 端口！

# ===== 8. 清理测试文件 =====
rm /var/www/html/info.php    # 安全考虑，用完删除
```

### Lab 2: 创建自定义 systemd service

**目标**：编写一个 systemd service 管理自定义 Python 应用。

```bash
# ===== 1. 创建应用目录 =====
mkdir -p /opt/myapp
cat > /opt/myapp/app.py << 'PYEOF'
#!/usr/bin/env python3
"""简单的 HTTP 服务，用于演示 systemd 管理"""
import http.server
import socketserver
import os
import signal
import sys
import time
from datetime import datetime

PORT = 8080
PID_FILE = "/var/run/myapp.pid"

def write_pid():
    with open(PID_FILE, 'w') as f:
        f.write(str(os.getpid()))

def cleanup(signum, frame):
    print(f"\n[{datetime.now()}] Received signal {signum}, shutting down...")
    if os.path.exists(PID_FILE):
        os.remove(PID_FILE)
    sys.exit(0)

signal.signal(signal.SIGTERM, cleanup)
signal.signal(signal.SIGINT, cleanup)
signal.signal(signal.SIGHUP, lambda s, f: print(f"[{datetime.now()}] SIGHUP received - reload config"))

class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-type', 'text/html')
        self.end_headers()
        self.wfile.write(f"<h1>MyApp Running (PID: {os.getpid()})</h1>".encode())
        self.wfile.write(f"<p>Time: {datetime.now()}</p>".encode())

write_pid()
print(f"[{datetime.now()}] MyApp starting on port {PORT}")

with socketserver.TCPServer(("", PORT), Handler) as httpd:
    print(f"[{datetime.now()}] Server running at http://0.0.0.0:{PORT}")
    httpd.serve_forever()
PYEOF

chmod +x /opt/myapp/app.py

# ===== 2. 创建运行用户 =====
useradd -r -s /sbin/nologin appuser

# ===== 3. 编写 systemd service =====
cat > /etc/systemd/system/myapp.service << 'EOF'
[Unit]
Description=My Custom Python Application
Documentation=https://example.com/myapp
After=network.target

[Service]
Type=simple
User=appuser
Group=appuser
WorkingDirectory=/opt/myapp
ExecStart=/usr/bin/python3 /opt/myapp/app.py
Restart=on-failure
RestartSec=5s
StandardOutput=journal
StandardError=journal
SyslogIdentifier=myapp

# 安全加固
NoNewPrivileges=true
ProtectSystem=strict
ReadWritePaths=/var/run
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF

# ===== 4. 启用并启动 =====
systemctl daemon-reload
systemctl enable --now myapp

# ===== 5. 验证 =====
systemctl status myapp
curl http://localhost:8080

# 查看日志
journalctl -u myapp -f

# ===== 6. 测试各种操作 =====
systemctl restart myapp           # 重启
systemctl stop myapp              # 停止
systemctl start myapp             # 启动
systemctl disable myapp           # 取消开机自启
systemctl enable --now myapp      # 重新启用

# 测试自动重启
kill $(cat /var/run/myapp.pid)    # 杀死进程
sleep 6
systemctl status myapp            # 应该自动重启了（Restart=on-failure）
```

### Lab 3: 配置 logrotate

**目标**：为 Lab 2 的 myapp 配置日志轮转。

```bash
# ===== 1. 确认 myapp 日志位置 =====
journalctl -u myapp --no-pager | head -5

# ===== 2. 修改 myapp 使其写文件日志 =====
# 修改 app.py 中的输出，使其同时写入文件
cat > /opt/myapp/app.py << 'PYEOF'
#!/usr/bin/env python3
import http.server
import socketserver
import os
import signal
import sys
import logging
from datetime import datetime

PORT = 8080
PID_FILE = "/var/run/myapp.pid"
LOG_FILE = "/var/log/myapp/myapp.log"

# 配置日志
os.makedirs(os.path.dirname(LOG_FILE), exist_ok=True)
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s [%(levelname)s] %(message)s',
    handlers=[
        logging.FileHandler(LOG_FILE),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger('myapp')

def write_pid():
    with open(PID_FILE, 'w') as f:
        f.write(str(os.getpid()))

def cleanup(signum, frame):
    logger.info(f"Received signal {signum}, shutting down...")
    if os.path.exists(PID_FILE):
        os.remove(PID_FILE)
    sys.exit(0)

signal.signal(signal.SIGTERM, cleanup)
signal.signal(signal.SIGINT, cleanup)
signal.signal(signal.SIGHUP, lambda s, f: logger.info("SIGHUP received - reloading config"))

class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        logger.info(f"GET {self.path} from {self.client_address[0]}")
        self.send_response(200)
        self.send_header('Content-type', 'text/html')
        self.end_headers()
        self.wfile.write(f"<h1>MyApp (PID: {os.getpid()})</h1>".encode())

write_pid()
logger.info(f"MyApp starting on port {PORT}")

with socketserver.TCPServer(("", PORT), Handler) as httpd:
    logger.info(f"Server running at http://0.0.0.0:{PORT}")
    httpd.serve_forever()
PYEOF

# 设置日志目录权限
mkdir -p /var/log/myapp
chown appuser:appuser /var/log/myapp

# 重启服务
systemctl restart myapp

# 生成一些日志
for i in $(seq 1 20); do curl -s http://localhost:8080 > /dev/null; done
cat /var/log/myapp/myapp.log

# ===== 3. 配置 logrotate =====
cat > /etc/logrotate.d/myapp << 'EOF'
/var/log/myapp/*.log {
    daily
    rotate 14
    missingok
    notifempty
    compress
    delaycompress
    dateext
    dateformat -%Y%m%d
    create 0640 appuser appuser
    postrotate
        # 发送 USR1 信号让应用重新打开日志文件
        [ -f /var/run/myapp.pid ] && kill -USR1 $(cat /var/run/myapp.pid) 2>/dev/null || true
    endscript
}
EOF

# ===== 4. 测试 logrotate =====
# dry-run 模式
logrotate -d /etc/logrotate.d/myapp

# 强制执行
logrotate -f /etc/logrotate.d/myapp

# 查看结果
ls -la /var/log/myapp/
# 应该看到 myapp.log 和 myapp.log-YYYYMMDD（或 myapp.log.1）
```

### Cloud-Lab: 创建 ECS 并配置安全访问

**目标**：从零创建 ECS 实例，配置 SSH 密钥登录和安全组。

**步骤**：

**Step 1: 创建 SSH 密钥对**

```bash
# 在本地机器执行
ssh-keygen -t ed25519 -C "devops-learner" -f ~/.ssh/devops-learner
```

**Step 2: 在阿里云控制台导入公钥**

1. 登录 ECS 控制台 → 网络与安全 → 密钥对
2. 点击"创建密钥对" → "导入已有密钥"
3. 名称：`devops-learner`
4. 粘贴 `~/.ssh/devops-learner.pub` 的内容
5. 确认创建

**Step 3: 创建安全组**

1. ECS 控制台 → 网络与安全 → 安全组
2. 创建安全组：
   - 名称：`sg-devops-learner`
   - 网络类型：专有网络
   - 选择已有 VPC 或创建新 VPC
3. 添加入方向规则：

| 协议 | 端口 | 授权对象 | 说明 |
|------|------|---------|------|
| TCP | 22 | 你的公网 IP/32 | SSH |
| TCP | 80 | 0.0.0.0/0 | HTTP |
| TCP | 443 | 0.0.0.0/0 | HTTPS |
| ICMP | -1/-1 | 0.0.0.0/0 | Ping |

**Step 4: 创建 ECS 实例**

1. 创建实例：
   - 付费方式：按量付费
   - 地域：华东1（杭州）
   - 规格：ecs.t6-c1m1.large（2vCPU 2GiB）或学生免费机型
   - 镜像：Alibaba Cloud Linux 3
   - 存储：系统盘 40G ESSD Entry
   - 网络：选择 Step 3 的 VPC 和交换机
   - 安全组：选择 `sg-devops-learner`
   - 登录凭证：密钥对 → `devops-learner`
2. 确认创建

**Step 5: 连接并验证**

```bash
# 获取公网 IP（控制台或 CLI）
ECS_IP=$(aliyun ecs DescribeInstances --InstanceIds '["i-xxxxx"]' \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['Instances']['Instance'][0]['PublicIpAddress']['IpAddress'][0])")

# SSH 连接
ssh -i ~/.ssh/devops-learner root@${ECS_IP}

# 验证
hostnamectl
cat /etc/os-release
ip addr show
```

**Step 6: 安全加固**

```bash
# 在 ECS 上执行

# 1. 创建普通用户
useradd -m -G wheel alice
# 配置 alice 的 SSH 密钥
mkdir -p /home/alice/.ssh
cp /root/.ssh/authorized_keys /home/alice/.ssh/authorized_keys
chown -R alice:alice /home/alice/.ssh
chmod 700 /home/alice/.ssh
chmod 600 /home/alice/.ssh/authorized_keys

# 2. 给 alice sudo 权限
cat > /etc/sudoers.d/alice << 'EOF'
alice ALL=(ALL) ALL
EOF
chmod 0440 /etc/sudoers.d/alice

# 3. 加固 SSH
cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak
cat > /tmp/sshd_hardening.sh << 'SCRIPT'
#!/bin/bash
SSHD_CONFIG="/etc/ssh/sshd_config"
sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' $SSHD_CONFIG
sed -i 's/^#*PermitRootLogin.*/PermitRootLogin no/' $SSHD_CONFIG
echo "AllowUsers alice" >> $SSHD_CONFIG
systemctl restart sshd
SCRIPT
bash /tmp/sshd_hardening.sh

# 4. 用 alice 重新登录测试
# 退出 root，用 alice 登录
exit
ssh -i ~/.ssh/devops-learner alice@${ECS_IP}

# 5. 验证 sudo
sudo whoami    # 应输出 root
```

**Step 7: 清理（学习完毕后）**

```bash
# 释放 ECS 实例（按量付费停止后仍计费，需释放）
aliyun ecs DeleteInstance --InstanceId i-xxxxx --Force true

# 删除安全组
aliyun ecs DeleteSecurityGroup --SecurityGroupId sg-xxxxx

# 删除密钥对
aliyun ecs DeleteKeyPairs --KeyPairNames '["devops-learner"]'
```

> **省钱提示**：按量付费 ECS 停机后仍收取存储费用。不使用时请释放实例，或使用"按量付费实例停机不收费"功能（需手动开启，且 IP 会释放）。

---

## 8. 本模块小结

恭喜你完成了 Linux 进阶模块！你学到了：

| 技能 | 核心命令/概念 |
|------|-------------|
| systemd 管理 | `systemctl`, unit file, target, 依赖管理 |
| 用户权限 | `useradd`, `chmod`, ACL, `sudoers`, PAM |
| 存储管理 | `fdisk`, `mkfs`, `mount`, `fstab`, LVM |
| 进程排查 | `top`, `vmstat`, `iostat`, `ps`, `kill`, `nice` |
| 日志系统 | `journalctl`, `logrotate`, `/var/log` |
| 阿里云 ECS | 实例创建, SSH 密钥, 安全组 |

**下一步**：完成 [checkpoint.md](checkpoint.md) 自测，通过后进入 Module 02: Shell 脚本与自动化。
