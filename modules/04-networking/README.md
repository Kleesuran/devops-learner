# Module 04: 网络基础

> 预计学习时间：4 天
>
> 本模块深入理解计算机网络核心概念，从 TCP/IP 协议栈到 DNS 解析，从 HTTP/HTTPS 到防火墙配置。结合阿里云 VPC、SLB 等云服务进行实战，掌握网络排查工具的使用。

## 目录

- [1. TCP/IP 协议栈](#1-tcpip-协议栈)
  - [1.1 四层模型](#11-四层模型)
  - [1.2 每层关键协议](#12-每层关键协议)
  - [1.3 TCP 三次握手与四次挥手](#13-tcp-三次握手与四次挥手)
  - [1.4 TCP vs UDP](#14-tcp-vs-udp)
- [2. DNS 解析流程](#2-dns-解析流程)
  - [2.1 DNS 基本概念](#21-dns-基本概念)
  - [2.2 递归与迭代查询](#22-递归与迭代查询)
  - [2.3 记录类型](#23-记录类型)
  - [2.4 DNS 排查](#24-dns-排查)
- [3. HTTP/HTTPS 深入](#3-httphttps-深入)
  - [3.1 HTTP 请求与响应](#31-http-请求与响应)
  - [3.2 HTTP 状态码](#32-http-状态码)
  - [3.3 HTTP 方法](#33-http-方法)
  - [3.4 HTTPS 与 TLS 握手](#34-https-与-tls-握手)
  - [3.5 HTTP/2 与 HTTP/3](#35-http2-与-http3)
- [4. 防火墙](#4-防火墙)
  - [4.1 iptables 基础](#41-iptables-基础)
  - [4.2 iptables 规则配置](#42-iptables-规则配置)
  - [4.3 firewalld zone 概念](#43-firewalld-zone-概念)
- [5. 网络排查工具](#5-网络排查工具)
  - [5.1 tcpdump 抓包](#51-tcpdump-抓包)
  - [5.2 curl 深入使用](#52-curl-深入使用)
  - [5.3 dig 域名查询](#53-dig-域名查询)
  - [5.4 ss 与 ip 命令](#54-ss-与-ip-命令)
  - [5.5 traceroute 路由追踪](#55-traceroute-路由追踪)
  - [5.6 排查实战思路](#56-排查实战思路)
- [6. 阿里云网络集成](#6-阿里云网络集成)
  - [6.1 VPC 网络规划](#61-vpc-网络规划)
  - [6.2 安全组与 NACL](#62-安全组与-nacl)
  - [6.3 SLB/ALB 配置](#63-slb alb-配置)
- [7. 动手实验](#7-动手实验)
  - [Lab 1: DNS 排查练习](#lab-1-dns-排查练习)
  - [Lab 2: iptables 规则配置](#lab-2-iptables-规则配置)
  - [Cloud-Lab: 规划 VPC 拓扑，配置 SLB 分发流量](#cloud-lab-规划-vpc-拓扑配置-slb-分发流量)
- [8. 本模块小结](#8-本模块小结)

---

## 1. TCP/IP 协议栈

### 1.1 四层模型

TCP/IP 模型将网络通信分为四层（对应 OSI 七层模型的简化版）：

```
┌─────────────────────────────────────────────────────────────┐
│  应用层 (Application)                                       │
│  HTTP, HTTPS, DNS, SSH, FTP, SMTP, MySQL Protocol          │
│  数据单位：Message（消息）                                    │
│  功能：为应用程序提供网络服务接口                              │
├─────────────────────────────────────────────────────────────┤
│  传输层 (Transport)                                         │
│  TCP, UDP                                                   │
│  数据单位：Segment（TCP）/ Datagram（UDP）                    │
│  功能：端到端通信、可靠性保证、流量控制                         │
├─────────────────────────────────────────────────────────────┤
│  网络层 (Internet)                                          │
│  IP, ICMP, ARP                                              │
│  数据单位：Packet（数据包）                                   │
│  功能：路由选择、逻辑寻址（IP 地址）                           │
├─────────────────────────────────────────────────────────────┤
│  网络接口层 (Link/Network Interface)                         │
│  Ethernet, Wi-Fi, PPP                                       │
│  数据单位：Frame（帧）                                       │
│  功能：物理寻址（MAC 地址）、物理传输                          │
└─────────────────────────────────────────────────────────────┘

对比 OSI 七层模型：
  OSI:  应用层 + 表示层 + 会话层  →  TCP/IP: 应用层
  OSI:  传输层                    →  TCP/IP: 传输层
  OSI:  网络层                    →  TCP/IP: 网络层
  OSI:  数据链路层 + 物理层       →  TCP/IP: 网络接口层
```

**数据封装过程**：

```
应用数据 "Hello"
    │
    ▼ [应用层] 添加应用层头部（如 HTTP 头）
    │  HTTP Message: "GET / HTTP/1.1\r\n..."
    │
    ▼ [传输层] 添加 TCP/UDP 头部（源端口、目标端口、序号等）
    │  TCP Segment: [TCP Header | HTTP Message]
    │
    ▼ [网络层] 添加 IP 头部（源 IP、目标 IP、TTL 等）
    │  IP Packet: [IP Header | TCP Segment]
    │
    ▼ [网络接口层] 添加帧头部和尾部（源 MAC、目标 MAC、FCS）
    │  Ethernet Frame: [Frame Header | IP Packet | FCS]
    │
    ▼ 物理传输（电信号/光信号）
```

### 1.2 每层关键协议

| 层级 | 协议 | 说明 |
|------|------|------|
| 应用层 | HTTP/HTTPS | Web 浏览 |
| | DNS | 域名解析（端口 53） |
| | SSH | 安全远程登录（端口 22） |
| | FTP/SFTP | 文件传输（端口 21/22） |
| | SMTP | 邮件发送（端口 25/587） |
| | MySQL Protocol | 数据库通信（端口 3306） |
| 传输层 | TCP | 可靠、面向连接、有序传输 |
| | UDP | 不可靠、无连接、快速传输 |
| 网络层 | IP | 逻辑寻址和路由 |
| | ICMP | 网络诊断（ping、traceroute） |
| | ARP | IP 地址到 MAC 地址的映射 |
| 网络接口层 | Ethernet | 局域网通信 |
| | Wi-Fi | 无线局域网 |

**常见端口速查**：

| 端口 | 协议 | 服务 |
|------|------|------|
| 22 | TCP | SSH |
| 25 | TCP | SMTP |
| 53 | TCP/UDP | DNS |
| 80 | TCP | HTTP |
| 443 | TCP | HTTPS |
| 3306 | TCP | MySQL |
| 5432 | TCP | PostgreSQL |
| 6379 | TCP | Redis |
| 8080 | TCP | HTTP 备用 |
| 9090 | TCP | Prometheus |
| 27017 | TCP | MongoDB |

### 1.3 TCP 三次握手与四次挥手

**三次握手（建立连接）**：

```
客户端 (Client)                    服务端 (Server)
    │                                  │
    │──── SYN (seq=x) ────────────────→│  第一次：客户端发起连接请求
    │                                  │
    │←─── SYN+ACK (seq=y, ack=x+1) ───│  第二次：服务端确认并发起自己的请求
    │                                  │
    │──── ACK (ack=y+1) ──────────────→│  第三次：客户端确认
    │                                  │
    │       连接建立，可以传输数据        │
```

为什么需要三次？
- 第一次：客户端确认自己能发送，服务端能接收
- 第二次：服务端确认自己能发送，客户端能接收
- 第三次：服务端确认客户端能接收（如果缺少第三次，服务端不知道客户端是否收到了自己的 SYN）

> **SYN Flood 攻击**：攻击者发送大量 SYN 但不完成第三次握手，耗尽服务端连接队列。防御方法：SYN Cookie、限制半连接数、使用防火墙过滤。

**四次挥手（断开连接）**：

```
客户端 (Client)                    服务端 (Server)
    │                                  │
    │──── FIN (seq=u) ────────────────→│  第一次：客户端请求断开
    │                                  │
    │←─── ACK (ack=u+1) ──────────────│  第二次：服务端确认（但可能还有数据要发）
    │                                  │
    │←─── FIN (seq=w) ────────────────│  第三次：服务端也请求断开
    │                                  │
    │──── ACK (ack=w+1) ──────────────→│  第四次：客户端确认
    │                                  │
    │   等待 2*MSL 后完全关闭            │
```

为什么需要四次？
- TCP 是全双工的，每个方向需要独立关闭
- 服务端收到 FIN 后可能还有数据要发送，所以 ACK 和 FIN 分开发

**TIME_WAIT 状态**：
- 主动关闭方进入 TIME_WAIT 状态，持续 2*MSL（Maximum Segment Lifetime，通常 60 秒）
- 目的：确保最后的 ACK 到达对方；等待网络中残留的数据包消失
- 大量 TIME_WAIT 会导致端口耗尽，可通过 `sysctl` 调整：

```bash
# 查看当前状态
ss -ant | awk '{print $1}' | sort | uniq -c | sort -rn

# 查看 TCP 相关内核参数
sysctl net.ipv4.tcp_tw_reuse
sysctl net.ipv4.tcp_fin_timeout
sysctl net.ipv4.ip_local_port_range
```

### 1.4 TCP vs UDP

| 特性 | TCP | UDP |
|------|-----|-----|
| 连接 | 面向连接（三次握手） | 无连接 |
| 可靠性 | 可靠（确认、重传、排序） | 不可靠（尽力而为） |
| 顺序 | 保证顺序 | 不保证 |
| 流量控制 | 有（滑动窗口） | 无 |
| 拥塞控制 | 有 | 无 |
| 头部开销 | 20 字节 | 8 字节 |
| 速度 | 较慢 | 较快 |
| 应用场景 | Web、SSH、数据库、文件传输 | DNS、视频流、游戏、VoIP |

---

## 2. DNS 解析流程

### 2.1 DNS 基本概念

**DNS**（Domain Name System）将人类可读的域名（如 `www.example.com`）转换为机器可读的 IP 地址。

```
用户输入：www.example.com
    │
    ▼
DNS 解析结果：
    A 记录    → 93.184.216.34（IPv4 地址）
    AAAA 记录 → 2606:2800:220:1:248:1893:25c8:1946（IPv6 地址）
```

**DNS 层级结构**：

```
. (根域名)
├── com. (顶级域名 TLD)
│   ├── example.com. (二级域名)
│   │   ├── www.example.com. (主机名)
│   │   ├── api.example.com.
│   │   └── mail.example.com.
│   └── google.com.
├── org.
│   └── wikipedia.org.
└── cn. (国家顶级域名)
    └── aliyun.com.
```

### 2.2 递归与迭代查询

```
浏览器缓存 → 操作系统缓存 → 本地 DNS 服务器 → 根 DNS → TLD DNS → 权威 DNS

详细流程：

1. 用户请求 www.example.com
2. 检查浏览器缓存 → 未命中
3. 检查操作系统缓存（/etc/hosts, nscd） → 未命中
4. 向本地 DNS 服务器（递归查询）发起请求
   ┌─────────────────────────────────────────────────────────┐
   │ 本地 DNS 服务器（如 223.5.5.5 阿里 DNS）                 │
   │ 收到递归查询请求，负责返回最终结果                         │
   └─────────────────────────────────────────────────────────┘
5. 本地 DNS 向根 DNS 服务器查询（迭代查询）
   → 根 DNS 回复：去找 .com TLD 服务器
6. 本地 DNS 向 .com TLD 服务器查询
   → TLD 回复：去找 example.com 的权威 DNS（ns1.example.com）
7. 本地 DNS 向权威 DNS 查询
   → 权威 DNS 回复：www.example.com → 93.184.216.34
8. 本地 DNS 缓存结果并返回给用户

TTL（Time To Live）：缓存有效期，单位秒
  - TTL=300 → 缓存 5 分钟
  - TTL=86400 → 缓存 24 小时
```

### 2.3 记录类型

| 记录类型 | 说明 | 示例 |
|---------|------|------|
| **A** | IPv4 地址 | `www.example.com → 93.184.216.34` |
| **AAAA** | IPv6 地址 | `www.example.com → 2606:2800:...` |
| **CNAME** | 别名（指向另一个域名） | `www.example.com → example.cdn.net` |
| **MX** | 邮件交换记录（优先级 + 域名） | `example.com → 10 mail.example.com` |
| **TXT** | 文本记录（SPF、DKIM、验证等） | `example.com → "v=spf1 include:..."` |
| **NS** | 域名服务器记录 | `example.com → ns1.example.com` |
| **SOA** | 权威域名起始记录（区域信息） | 包含主 NS、管理员邮箱、序列号等 |
| **SRV** | 服务定位记录 | `_sip._tcp.example.com → 0 5 5060 sip.example.com` |
| **PTR** | 反向解析（IP → 域名） | `34.216.184.93.in-addr.arpa → www.example.com` |

**常见应用场景**：

```
# A 记录 — 最常用，将域名指向 IP
www.example.com    A     93.184.216.34

# CNAME — 将域名指向另一个域名（常用于 CDN）
www.example.com    CNAME example.cdn.dnsv1.com

# MX — 邮件路由（数字越小优先级越高）
example.com        MX    10 mail1.example.com
example.com        MX    20 mail2.example.com

# TXT — SPF 记录（防止邮件伪造）
example.com        TXT   "v=spf1 include:_spf.google.com ~all"

# TXT — 域名所有权验证（Let's Encrypt 等）
_acme-challenge.example.com  TXT  "challenge-token-xxxxx"
```

### 2.4 DNS 排查

```bash
# ===== dig（最强大的 DNS 查询工具） =====
dig example.com                        # 查询 A 记录
dig example.com AAAA                   # 查询 AAAA 记录
dig example.com MX                     # 查询 MX 记录
dig example.com NS                     # 查询 NS 记录
dig example.com TXT                    # 查询 TXT 记录
dig example.com ANY                    # 查询所有记录（部分 DNS 服务器已禁止）

# 指定 DNS 服务器
dig @8.8.8.8 example.com              # 使用 Google DNS
dig @223.5.5.5 example.com            # 使用阿里 DNS
dig @1.1.1.1 example.com              # 使用 Cloudflare DNS

# 显示完整解析过程（追踪迭代查询）
dig +trace example.com

# 只看答案部分
dig +short example.com

# 查看 TTL
dig +nocmd example.com A +noall +answer

# ===== nslookup（简单查询） =====
nslookup example.com
nslookup -type=MX example.com
nslookup example.com 8.8.8.8          # 指定 DNS 服务器

# ===== host（最简单的查询） =====
host example.com
host -t MX example.com
host -t ANY example.com

# ===== 排查常见问题 =====
# 1. 检查本地 DNS 配置
cat /etc/resolv.conf

# 2. 清除本地 DNS 缓存
# systemd-resolved
sudo resolvectl flush-caches
# 或 nscd
sudo systemctl restart nscd

# 3. 检查 /etc/hosts
cat /etc/hosts

# 4. 测试不同 DNS 服务器
for dns in 223.5.5.5 8.8.8.8 1.1.1.1; do
    echo "=== DNS: $dns ==="
    dig @$dns example.com +short
done
```

---

## 3. HTTP/HTTPS 深入

### 3.1 HTTP 请求与响应

**HTTP 请求格式**：

```
GET /api/users?page=1&limit=10 HTTP/1.1\r\n          ← 请求行（方法 URL 协议版本）
Host: api.example.com\r\n                             ← 请求头
User-Agent: curl/7.68.0\r\n
Accept: application/json\r\n
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9...\r\n
\r\n                                                   ← 空行（分隔头部和体）
{name: "Alice"}                                       ← 请求体（GET 通常没有）
```

**HTTP 响应格式**：

```
HTTP/1.1 200 OK\r\n                                   ← 状态行（协议 状态码 原因）
Content-Type: application/json\r\n                    ← 响应头
Content-Length: 45\r\n
Date: Mon, 06 Jan 2025 10:00:00 GMT\r\n
Server: nginx/1.24.0\r\n
\r\n                                                   ← 空行
{"users": [{"id": 1, "name": "Alice"}]}              ← 响应体
```

### 3.2 HTTP 状态码

| 范围 | 类别 | 说明 |
|------|------|------|
| 1xx | 信息性 | 请求已接收，继续处理 |
| 2xx | 成功 | 请求成功处理 |
| 3xx | 重定向 | 需要进一步操作 |
| 4xx | 客户端错误 | 请求有误 |
| 5xx | 服务端错误 | 服务器处理失败 |

**常用状态码**：

| 状态码 | 含义 | 场景 |
|--------|------|------|
| 200 | OK | 请求成功 |
| 201 | Created | 资源创建成功（POST） |
| 204 | No Content | 成功但无返回内容（DELETE） |
| 301 | Moved Permanently | 永久重定向（SEO 相关） |
| 302 | Found | 临时重定向 |
| 304 | Not Modified | 缓存有效，使用缓存 |
| 400 | Bad Request | 请求格式错误 |
| 401 | Unauthorized | 未认证（需要登录） |
| 403 | Forbidden | 已认证但无权限 |
| 404 | Not Found | 资源不存在 |
| 405 | Method Not Allowed | HTTP 方法不支持 |
| 429 | Too Many Requests | 请求过于频繁（限流） |
| 500 | Internal Server Error | 服务器内部错误 |
| 502 | Bad Gateway | 网关/代理收到无效响应 |
| 503 | Service Unavailable | 服务不可用（过载/维护） |
| 504 | Gateway Timeout | 网关超时 |

**DevOps 关注点**：
- 502/504 通常表示后端服务挂了或响应太慢
- 429 表示触发了限流
- 监控中应关注 4xx 和 5xx 的比例

### 3.3 HTTP 方法

| 方法 | 语义 | 幂等性 | 请求体 | 典型用途 |
|------|------|--------|--------|---------|
| GET | 获取资源 | 幂等 | 无 | 查询数据 |
| POST | 创建资源 | 非幂等 | 有 | 提交表单、创建记录 |
| PUT | 全量更新 | 幂等 | 有 | 替换整个资源 |
| PATCH | 部分更新 | 非幂等 | 有 | 修改资源的某些字段 |
| DELETE | 删除资源 | 幂等 | 通常无 | 删除记录 |
| HEAD | 获取头部 | 幂等 | 无 | 检查资源是否存在/大小 |
| OPTIONS | 查询支持的方法 | 幂等 | 无 | CORS 预检请求 |

**幂等性**：同一请求执行一次和执行多次效果相同。
- GET、PUT、DELETE 是幂等的
- POST 不是（每次可能创建不同资源）

### 3.4 HTTPS 与 TLS 握手

HTTPS = HTTP + TLS（Transport Layer Security），提供加密、认证、完整性保护。

**TLS 1.2 握手过程**：

```
客户端 (Browser)                    服务端 (Server)
    │                                  │
    │──── ClientHello ────────────────→│  支持的 TLS 版本、加密套件列表、随机数
    │                                  │
    │←─── ServerHello ────────────────│  选定的 TLS 版本、加密套件、随机数
    │←─── Certificate ────────────────│  服务端证书（含公钥）
    │←─── ServerKeyExchange ──────────│  密钥交换参数
    │←─── ServerHelloDone ────────────│  服务端握手完成
    │                                  │
    │  [验证证书链]                     │
    │  [生成预主密钥]                   │
    │                                  │
    │──── ClientKeyExchange ──────────→│  加密的预主密钥
    │──── ChangeCipherSpec ───────────→│  切换到加密通信
    │──── Finished ───────────────────→│  握手完成（加密的）
    │                                  │
    │←─── ChangeCipherSpec ───────────│  切换到加密通信
    │←─── Finished ───────────────────│  握手完成
    │                                  │
    │     加密通信开始（使用对称加密）    │
```

**TLS 1.3 握手（更快，只需 1-RTT）**：

```
客户端                                服务端
    │──── ClientHello ────────────────→│
    │                                  │
    │←─── ServerHello ────────────────│
    │←─── Certificate ────────────────│
    │←─── Finished ───────────────────│
    │                                  │
    │──── Finished ───────────────────→│
    │                                  │
    │     加密通信开始                   │
```

**证书相关**：

```bash
# 查看证书信息
echo | openssl s_client -connect example.com:443 -servername example.com 2>/dev/null | openssl x509 -noout -dates -subject -issuer

# 查看证书详情
openssl x509 -in cert.pem -text -noout

# 检查证书链
openssl s_client -connect example.com:443 -showcerts

# 测试 TLS 版本
openssl s_client -connect example.com:443 -tls1_2
openssl s_client -connect example.com:443 -tls1_3
```

### 3.5 HTTP/2 与 HTTP/3

| 特性 | HTTP/1.1 | HTTP/2 | HTTP/3 |
|------|----------|--------|--------|
| 传输协议 | TCP | TCP | QUIC (基于 UDP) |
| 多路复用 | 无（队头阻塞） | 有（流） | 有（无 TCP 队头阻塞） |
| 头部压缩 | 无 | HPACK | QPACK |
| 服务器推送 | 无 | 有 | 有 |
| 二进制格式 | 文本 | 二进制 | 二进制 |
| 连接迁移 | 无 | 无 | 有（切换网络不断连） |

> **HTTP/2 优化注意**：由于多路复用，不再需要合并文件（sprite、concat），反而应该拆分文件以利用缓存。

---

## 4. 防火墙

### 4.1 iptables 基础

`iptables` 是 Linux 内核级防火墙，基于 Netfilter 框架。

**核心概念**：

```
iptables 的四表五链：

表（Tables）— 功能分类：
  raw     — 连接追踪（极少用）
  filter  — 包过滤（最常用，默认表）
  nat     — 网络地址转换
  mangle  — 数据包修改

链（Chains）— 数据包经过的路径：
  PREROUTING  — 路由决策前（nat, mangle）
  INPUT       — 发往本机的包（filter, nat, mangle）
  FORWARD     — 转发的包（filter, nat, mangle）
  OUTPUT      — 本机发出的包（filter, nat, mangle）
  POSTROUTING — 路由决策后（nat, mangle）

数据包流向：
  入站包：  PREROUTING → INPUT → 本机进程
  转发包：  PREROUTING → FORWARD → POSTROUTING
  出站包：  本机进程 → OUTPUT → POSTROUTING
```

**基本语法**：

```bash
iptables [-t table] command chain match-spec -j target

# command: -A（追加）, -I（插入）, -D（删除）, -L（列出）, -F（清空）
# chain: INPUT, OUTPUT, FORWARD
# match: -p（协议）, -s（源 IP）, -d（目标 IP）, --sport（源端口）, --dport（目标端口）, -i（入接口）, -o（出接口）
# target: ACCEPT, DROP, REJECT, LOG, RETURN
```

### 4.2 iptables 规则配置

```bash
# ===== 查看规则 =====
iptables -L -n -v                      # 列出所有规则（数字 IP，详细信息）
iptables -L INPUT -n --line-numbers    # 显示行号（方便删除）
iptables -t nat -L -n                  # 查看 NAT 表

# ===== 默认策略 =====
iptables -P INPUT DROP                 # 默认拒绝所有入站
iptables -P FORWARD DROP               # 默认拒绝所有转发
iptables -P OUTPUT ACCEPT              # 默认允许所有出站

# ===== 允许 loopback =====
iptables -A INPUT -i lo -j ACCEPT      # 允许本地回环

# ===== 允许已建立的连接 =====
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
# 这条规则非常重要！允许已建立连接的返回包通过

# ===== SSH =====
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
# 限制来源 IP
iptables -A INPUT -p tcp -s 1.2.3.4/32 --dport 22 -j ACCEPT

# ===== Web 服务 =====
iptables -A INPUT -p tcp --dport 80 -j ACCEPT
iptables -A INPUT -p tcp --dport 443 -j ACCEPT

# ===== ICMP（ping） =====
iptables -A INPUT -p icmp --icmp-type echo-request -j ACCEPT
iptables -A INPUT -p icmp --icmp-type echo-reply -j ACCEPT

# ===== DNS =====
iptables -A INPUT -p udp --dport 53 -j ACCEPT
iptables -A INPUT -p tcp --dport 53 -j ACCEPT

# ===== 限速（防暴力破解） =====
# 限制 SSH 连接：每分钟最多 4 个新连接
iptables -A INPUT -p tcp --dport 22 -m state --state NEW -m recent --set
iptables -A INPUT -p tcp --dport 22 -m state --state NEW -m recent --update --seconds 60 --hitcount 4 -j DROP

# ===== 日志记录 =====
iptables -A INPUT -j LOG --log-prefix "IPTABLES-DROP: " --log-level 4
# 被 DROP 的包会记录到 /var/log/messages 或 journalctl -k

# ===== 删除规则 =====
iptables -D INPUT 3                    # 删除 INPUT 链第 3 条规则
iptables -D INPUT -p tcp --dport 8080 -j ACCEPT   # 按规则内容删除

# ===== 插入规则 =====
iptables -I INPUT 1 -p tcp --dport 22 -j ACCEPT   # 插入到第 1 位

# ===== 保存规则 =====
# CentOS/RHEL
iptables-save > /etc/sysconfig/iptables
# 或
service iptables save

# Ubuntu/Debian（需要安装 iptables-persistent）
apt install iptables-persistent
netfilter-persistent save

# ===== 完整防火墙脚本示例 =====
#!/bin/bash
# firewall-setup.sh

# 清空现有规则
iptables -F
iptables -t nat -F
iptables -t mangle -F

# 默认策略
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

# 允许 loopback
iptables -A INPUT -i lo -j ACCEPT

# 允许已建立/相关连接
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT

# SSH（限制来源）
iptables -A INPUT -p tcp -s 10.0.0.0/8 --dport 22 -j ACCEPT

# HTTP/HTTPS
iptables -A INPUT -p tcp --dport 80 -j ACCEPT
iptables -A INPUT -p tcp --dport 443 -j ACCEPT

# ICMP
iptables -A INPUT -p icmp --icmp-type echo-request -j ACCEPT

# 记录被拒绝的包
iptables -A INPUT -j LOG --log-prefix "IPT-DROP: " --log-level 4

# 最终拒绝（带 ICMP 通知）
iptables -A INPUT -p tcp -j REJECT --reject-with tcp-reset
iptables -A INPUT -j DROP

echo "Firewall rules applied"
iptables -L -n -v
```

### 4.3 firewalld zone 概念

`firewalld` 是 CentOS 7+ / RHEL 7+ 的默认防火墙管理工具，提供更高层次的抽象。

**Zone（区域）** 概念：

| Zone | 说明 | 默认行为 |
|------|------|---------|
| drop | 丢弃所有入站，不允许任何连接 | 最严格 |
| block | 拒绝所有入站（返回 reject 消息） | 严格 |
| public | 公共网络，只允许选定的入站 | — |
| external | 外部网络，启用 masquerade（NAT） | — |
| dmz | DMZ 区域，只允许选定的入站 | — |
| work | 工作网络 | — |
| home | 家庭网络 | 较宽松 |
| internal | 内部网络 | 较宽松 |
| trusted | 信任所有连接 | 最宽松 |

```bash
# ===== 基本操作 =====
firewall-cmd --state                   # 检查状态
firewall-cmd --get-default-zone        # 查看默认 zone
firewall-cmd --get-active-zones       # 查看活跃 zone
firewall-cmd --get-zones               # 列出所有 zone
firewall-cmd --list-all                # 查看当前 zone 的所有规则

# ===== 设置默认 zone =====
firewall-cmd --set-default-zone=public

# ===== 服务管理 =====
firewall-cmd --add-service=http --permanent        # 永久添加 HTTP 服务
firewall-cmd --add-service=https --permanent
firewall-cmd --add-service=ssh --permanent
firewall-cmd --remove-service=dhcpv6-client --permanent  # 移除服务
firewall-cmd --reload                               # 重新加载

# ===== 端口管理 =====
firewall-cmd --add-port=8080/tcp --permanent        # 开放端口
firewall-cmd --add-port=3000-3010/tcp --permanent   # 开放端口范围
firewall-cmd --remove-port=8080/tcp --permanent     # 关闭端口
firewall-cmd --list-ports                           # 列出已开放端口

# ===== 富规则（Rich Rules） =====
# 允许特定 IP 访问 SSH
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="1.2.3.4" service name="ssh" accept'

# 拒绝特定 IP
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="10.0.0.100" reject'

# 限速
firewall-cmd --permanent --add-rich-rule='rule service name="ssh" limit value="4/m" accept'

# ===== Zone 与网卡绑定 =====
firewall-cmd --zone=public --add-interface=eth0     # 将 eth0 绑定到 public zone
firewall-cmd --zone=trusted --add-interface=eth1    # 将 eth1 绑定到 trusted zone

# ===== 查看完整配置 =====
firewall-cmd --list-all-zones
```

> **阿里云 ECS 注意**：阿里云推荐使用安全组作为第一道防线，ECS 内部可以不开 firewalld/iptables，或只做简单配置。安全组在网络层面过滤，性能更好。

---

## 5. 网络排查工具

### 5.1 tcpdump 抓包

`tcpdump` 是最常用的命令行抓包工具。

```bash
# ===== 基本用法 =====
tcpdump -i eth0                      # 抓取 eth0 接口的包
tcpdump -i any                       # 抓取所有接口
tcpdump -c 10                        # 只抓 10 个包
tcpdump -w capture.pcap              # 写入文件（可用 Wireshark 打开）
tcpdump -r capture.pcap              # 读取文件

# ===== 过滤表达式 =====
# 按 IP
tcpdump -i eth0 host 192.168.1.100               # 源或目标 IP
tcpdump -i eth0 src host 192.168.1.100           # 仅源 IP
tcpdump -i eth0 dst host 192.168.1.100           # 仅目标 IP

# 按端口
tcpdump -i eth0 port 80                          # 源或目标端口 80
tcpdump -i eth0 port 80 and host 10.0.0.1        # 组合条件

# 按协议
tcpdump -i eth0 tcp                              # 仅 TCP
tcpdump -i eth0 udp                              # 仅 UDP
tcpdump -i eth0 icmp                             # 仅 ICMP

# 按网络
tcpdump -i eth0 net 192.168.1.0/24               # 整个子网

# 组合条件
tcpdump -i eth0 "tcp port 80 and host 10.0.0.1"
tcpdump -i eth0 "tcp[tcpflags] & tcp-syn != 0"   # SYN 包（新建连接）

# ===== 实用场景 =====
# 排查 HTTP 请求
tcpdump -i eth0 -A -s 0 "tcp port 80"            # 显示 HTTP 内容

# 排查 DNS
tcpdump -i eth0 -n "udp port 53"                  # DNS 查询

# 排查连接问题
tcpdump -i eth0 -n "tcp[tcpflags] & tcp-rst != 0" # RST 包（连接被拒绝）

# 排查 SYN 风暴
tcpdump -i eth0 -n "tcp[tcpflags] & tcp-syn != 0" | awk '{print $3}' | sort | uniq -c | sort -rn

# ===== 输出解读 =====
# 14:30:00.123456 IP 10.0.0.1.54321 > 10.0.0.2.80: Flags [S], seq 12345
# 时间             协议 源IP.源端口 > 目标IP.目标端口  标志  序列号
#
# 标志：[S] SYN, [.] ACK, [P] PUSH, [F] FIN, [R] RST, [S.] SYN+ACK
```

### 5.2 curl 深入使用

```bash
# ===== 基本请求 =====
curl https://example.com                    # GET 请求
curl -X POST https://api.example.com/users  # POST 请求
curl -X PUT https://api.example.com/users/1 # PUT 请求
curl -X DELETE https://api.example.com/users/1

# ===== 查看响应详情 =====
curl -v https://example.com                 # 详细输出（含请求/响应头）
curl -I https://example.com                 # 只获取响应头（HEAD 请求）
curl -i https://example.com                 # 响应头 + 响应体

# ===== 发送数据 =====
# JSON 数据
curl -X POST https://api.example.com/users \
  -H "Content-Type: application/json" \
  -d '{"name": "Alice", "email": "alice@example.com"}'

# 表单数据
curl -X POST https://example.com/login \
  -d "username=alice&password=secret"

# 从文件发送
curl -X POST https://api.example.com/upload \
  -H "Content-Type: application/json" \
  -d @data.json

# ===== 认证 =====
curl -u username:password https://api.example.com    # Basic Auth
curl -H "Authorization: Bearer TOKEN" https://api.example.com  # Bearer Token
curl -b "session=abc123" https://example.com          # Cookie

# ===== 下载文件 =====
curl -O https://example.com/file.tar.gz              # 保存为原文件名
curl -o output.tar.gz https://example.com/file.tar.gz # 指定文件名
curl -C - -O https://example.com/large-file.zip      # 断点续传

# ===== 调试和诊断 =====
curl -w "\n---\nHTTP Code: %{http_code}\nTime Total: %{time_total}s\nTime Connect: %{time_connect}s\nTime TTFB: %{time_starttransfer}s\nSize: %{size_download} bytes\n" \
  -o /dev/null -s https://example.com

# 输出：
# ---
# HTTP Code: 200
# Time Total: 0.123s
# Time Connect: 0.045s
# Time TTFB: 0.100s
# Size: 1256 bytes

# HTTPS 调试
curl -v --tlsv1.2 https://example.com     # 查看 TLS 握手过程
curl --insecure https://self-signed.example.com  # 跳过证书验证（调试用！）

# 性能分析
curl -o /dev/null -s -w "DNS: %{time_namelookup}s\nConnect: %{time_connect}s\nTLS: %{time_appconnect}s\nFirst byte: %{time_starttransfer}s\nTotal: %{time_total}s\n" \
  https://example.com
```

### 5.3 dig 域名查询

（详见 [DNS 排查](#24-dns-排查) 部分）

### 5.4 ss 与 ip 命令

```bash
# ===== ss（Socket Statistics，替代 netstat） =====
ss -tlnp                           # 监听中的 TCP 端口（含进程信息）
ss -tlnp | grep nginx              # 查找 nginx 的监听端口
ss -antp                           # 所有 TCP 连接（含进程）
ss -s                              # 连接统计摘要
ss -tn state time-wait             # 查看 TIME_WAIT 连接
ss -tn state established           # 查看 ESTABLISHED 连接
ss -tn '( dport = :22 or sport = :22 )'  # SSH 相关连接

# 按状态统计
ss -ant | awk '{print $1}' | sort | uniq -c | sort -rn
# 输出示例：
#   1 State
#  50 ESTAB
#  10 TIME-WAIT
#   3 CLOSE-WAIT
#   1 LISTEN

# ===== ip 命令（替代 ifconfig/route/arp） =====
# 网络接口
ip addr show                       # 显示所有接口和 IP（等同 ifconfig）
ip addr show eth0                  # 指定接口
ip link show                       # 显示接口状态
ip link set eth0 up                # 启用接口
ip link set eth0 down              # 禁用接口

# IP 地址管理
ip addr add 192.168.1.100/24 dev eth0     # 添加 IP
ip addr del 192.168.1.100/24 dev eth0     # 删除 IP

# 路由
ip route show                      # 显示路由表（等同 route -n）
ip route add 10.0.0.0/8 via 192.168.1.1    # 添加路由
ip route del 10.0.0.0/8            # 删除路由
ip route get 8.8.8.8               # 查看到目标 IP 的路由

# ARP
ip neigh show                      # 显示 ARP 表（等同 arp -a）
ip neigh flush dev eth0            # 清除 ARP 缓存
```

### 5.5 traceroute 路由追踪

```bash
# 追踪到目标的路由路径
traceroute example.com
traceroute -n 8.8.8.8              # -n 不解析域名（更快）
traceroute -m 30 8.8.8.8           # 最大 30 跳

# mtr（结合 ping 和 traceroute，持续监控）
mtr example.com                    # 交互式界面
mtr -r -c 10 example.com           # 报告模式，发送 10 个包

# 输出解读：
# HOST: ecs-001        Loss%  Snt   Last   Avg  Best  Wrst StDev
# 1. gateway           0.0%    10    1.0   1.2   0.8   2.0   0.3
# 2. 10.0.0.1          0.0%    10    5.0   5.5   4.8   7.0   0.6
# 3. ???               (无响应，可能被防火墙阻止)
# 4. target            0.0%    10   10.0  10.5  9.8  12.0   0.5

# Loss% — 丢包率（> 5% 有问题）
# Last/Avg/Best/Wrst — 延迟（ms）
# StDev — 延迟抖动（大说明网络不稳定）
```

### 5.6 排查实战思路

```
网络排查流程图：

  无法访问某个服务
       │
       ├─→ 1. 检查本地网络
       │    ├─ ip addr show → 有 IP 吗？
       │    ├─ ip route show → 有默认路由吗？
       │    └─ ping 网关 → 网关可达吗？
       │
       ├─→ 2. 检查 DNS
       │    ├─ dig example.com → 能解析到 IP 吗？
       │    ├─ dig @8.8.8.8 example.com → 换 DNS 服务器能解析吗？
       │    └─ cat /etc/resolv.conf → DNS 配置正确吗？
       │
       ├─→ 3. 检查连通性
       │    ├─ ping <目标IP> → 能 ping 通吗？（ICMP）
       │    ├─ traceroute <目标IP> → 在哪一跳断了？
       │    └─ curl -v http://目标IP → TCP 能连上吗？
       │
       ├─→ 4. 检查端口
       │    ├─ ss -tlnp → 服务在监听吗？
       │    ├─ curl -v http://目标:端口 → 端口可达吗？
       │    └─ tcpdump -i eth0 port 80 → 有包到达吗？
       │
       ├─→ 5. 检查防火墙
       │    ├─ iptables -L -n → 有 DROP 规则吗？
       │    ├─ firewall-cmd --list-all → 端口开放了吗？
       │    └─ 阿里云安全组 → 入站规则配置了吗？
       │
       └─→ 6. 检查应用
            ├─ systemctl status <服务> → 服务运行正常吗？
            ├─ journalctl -u <服务> → 有错误日志吗？
            └─ curl http://localhost:端口 → 本地能访问吗？
```

---

## 6. 阿里云网络集成

### 6.1 VPC 网络规划

**VPC**（Virtual Private Cloud）是阿里云的隔离网络环境。

```
VPC 网络结构：

┌─────────────────── VPC: 10.0.0.0/8 ──────────────────────┐
│                                                           │
│  ┌─── 交换机 (VSwitch): 10.0.1.0/24 ───┐               │
│  │  可用区：杭州 可用区 H                  │               │
│  │  用途：Web 服务器                      │               │
│  │  ECS: 10.0.1.10, 10.0.1.11           │               │
│  └───────────────────────────────────────┘               │
│                                                           │
│  ┌─── 交换机 (VSwitch): 10.0.2.0/24 ───┐               │
│  │  可用区：杭州 可用区 I                  │               │
│  │  用途：应用服务器                      │               │
│  │  ECS: 10.0.2.10, 10.0.2.11           │               │
│  └───────────────────────────────────────┘               │
│                                                           │
│  ┌─── 交换机 (VSwitch): 10.0.3.0/24 ───┐               │
│  │  可用区：杭州 可用区 H                  │               │
│  │  用途：数据库（私有子网）               │               │
│  │  RDS: 10.0.3.10                      │               │
│  └───────────────────────────────────────┘               │
│                                                           │
└───────────────────────────────────────────────────────────┘

VPC 网段规划建议：
  - 使用 RFC 1918 私有地址：10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16
  - 预留足够的地址空间（未来扩展）
  - 不同可用区使用不同交换机
  - 数据库放在私有子网（不分配公网 IP）
```

**学习推荐的 VPC 规划**：

```
VPC: 10.0.0.0/16（65536 个 IP，足够学习使用）

交换机：
  公网子网：10.0.1.0/24（可用区 H）— Web 服务器，有公网 IP
  公网子网：10.0.2.0/24（可用区 I）— 应用服务器，有公网 IP
  私有子网：10.0.3.0/24（可用区 H）— 数据库，无公网 IP
```

### 6.2 安全组与 NACL

**安全组**（Security Group）— 实例级防火墙：

```
安全组特点：
  - 作用于 ECS 实例级别
  - 支持"允许"规则（默认拒绝所有）
  - 有状态：返回流量自动放行
  - 支持组内互通规则

典型配置：
  Web 服务器安全组：
    入站：80/443 来自 0.0.0.0/0
    入站：22 来自管理员 IP
    出站：全部允许

  数据库安全组：
    入站：3306 来自应用服务器安全组
    出站：全部允许
```

**NACL**（Network ACL）— 子网级防火墙：

```
NACL 特点：
  - 作用于交换机（子网）级别
  - 支持"允许"和"拒绝"规则
  - 无状态：入站和出站需要分别配置
  - 规则按优先级排序

使用场景：
  - 在子网级别做粗粒度过滤
  - 阻止特定 IP 段访问整个子网
```

**安全组 vs NACL**：

| 特性 | 安全组 | NACL |
|------|--------|------|
| 作用级别 | ECS 实例 | 交换机（子网） |
| 规则类型 | 仅允许 | 允许 + 拒绝 |
| 状态 | 有状态 | 无状态 |
| 规则顺序 | 优先级排序 | 按编号排序 |
| 使用场景 | 精细控制 | 粗粒度过滤 |

### 6.3 SLB/ALB 配置

**SLB**（Server Load Balancer）— 负载均衡：

```
                    用户请求
                       │
                       ▼
              ┌─── SLB/ALB ───┐
              │  (公网 IP)      │
              └──┬────┬────┬──┘
                 │    │    │
            ┌────┘    │    └────┐
            ▼         ▼         ▼
        ┌──────┐ ┌──────┐ ┌──────┐
        │ECS-1 │ │ECS-2 │ │ECS-3 │   ← 后端服务器组
        │10.0.1│ │10.0.1│ │10.0.1│
        │ .10  │ │ .11  │ │ .12  │
        └──────┘ └──────┘ └──────┘
```

**SLB 类型**：

| 类型 | 说明 | 适用场景 |
|------|------|---------|
| CLB（传统型） | 四层（TCP/UDP）+ 七层（HTTP/HTTPS） | 通用负载均衡 |
| ALB（应用型） | 纯七层（HTTP/HTTPS/gRPC） | 微服务、容器化应用 |
| NLB（网络型） | 纯四层（TCP/UDP），高性能 | 高并发、低延迟场景 |

**ALB 核心概念**：

```
ALB 结构：
  ALB 实例
    └── 监听器 (Listener)
         └── 转发规则 (Rule)
              └── 服务器组 (Server Group)
                   └── 后端服务器 (ECS/ENI)

示例：
  ALB 实例: alb-devops
    ├── 监听器: HTTP:80
    │    └── 转发规则: /* → 服务器组 web-servers
    ├── 监听器: HTTPS:443
    │    └── 转发规则: /api/* → 服务器组 api-servers
    │    └── 转发规则: /* → 服务器组 web-servers
    └── 证书: example.com SSL 证书

  服务器组:
    web-servers:
      - ECS-1: 10.0.1.10:80 (权重 100)
      - ECS-2: 10.0.1.11:80 (权重 100)
    api-servers:
      - ECS-3: 10.0.2.10:8080
      - ECS-4: 10.0.2.11:8080
```

**健康检查**：

```
ALB 健康检查配置：
  协议: HTTP
  路径: /health
  端口: 80
  健康阈值: 3 次连续成功
  不健康阈值: 3 次连续失败
  检查间隔: 10 秒
  超时时间: 5 秒
  期望状态码: 200

后端服务器需要提供健康检查端点：
  GET /health → 200 OK
```

---

## 7. 动手实验

### Lab 1: DNS 排查练习

**目标**：掌握 DNS 排查工具和技巧。

```bash
# ===== 练习 1: 基本 DNS 查询 =====

# 1. 查询常见域名的 A 记录
dig +short www.aliyun.com
dig +short www.baidu.com
dig +short github.com

# 2. 查询不同类型的记录
dig +short aliyun.com MX           # 邮件记录
dig +short aliyun.com NS           # 域名服务器
dig +short aliyun.com TXT          # 文本记录
dig +short google.com AAAA         # IPv6 地址

# 3. 使用不同的 DNS 服务器
echo "=== 阿里 DNS (223.5.5.5) ==="
dig @223.5.5.5 +short example.com
echo "=== Google DNS (8.8.8.8) ==="
dig @8.8.8.8 +short example.com
echo "=== Cloudflare DNS (1.1.1.1) ==="
dig @1.1.1.1 +short example.com

# ===== 练习 2: DNS 追踪 =====

# 1. 追踪完整解析过程
dig +trace www.example.com

# 观察输出中的查询链：
# 根 DNS → .com TLD → example.com 权威 DNS → 最终答案

# 2. 查看 DNS 响应详情
dig example.com
# 关注以下字段：
# ;; ANSWER SECTION:    — 最终答案
# ;; AUTHORITY SECTION: — 权威 DNS
# ;; ADDITIONAL SECTION: — 附加信息
# ;; Query time:        — 查询耗时
# ;; SERVER:            — 使用的 DNS 服务器

# ===== 练习 3: DNS 问题排查 =====

# 场景 1: 域名无法解析
dig nonexistent.example.com
# 应返回 NXDOMAIN

# 场景 2: 检查 TTL
dig +nocmd example.com A +noall +answer
# 观察 TTL 值

# 场景 3: 验证 DNS 配置
# 检查 /etc/resolv.conf
cat /etc/resolv.conf

# 手动指定 DNS 服务器测试
dig @223.5.5.5 www.aliyun.com +short

# 场景 4: 检查本地 hosts 覆盖
echo "127.0.0.1 test.example.com" | sudo tee -a /etc/hosts
dig +short test.example.com        # 应返回 127.0.0.1（来自 hosts）
# 注意：dig 默认不查 hosts，使用 getent
getent hosts test.example.com      # 应返回 127.0.0.1
sudo sed -i '/test.example.com/d' /etc/hosts   # 清理

# ===== 练习 4: 编写 DNS 检查脚本 =====
cat > dns-check.sh << 'SCRIPT'
#!/bin/bash
set -euo pipefail

DOMAINS=(
    "www.aliyun.com"
    "www.baidu.com"
    "github.com"
    "www.google.com"
)

DNS_SERVERS=(
    "223.5.5.5"      # 阿里 DNS
    "119.29.29.29"   # 腾讯 DNS
    "8.8.8.8"        # Google DNS
    "1.1.1.1"        # Cloudflare DNS
)

echo "============================================"
echo "  DNS Resolution Check - $(date)"
echo "============================================"

for domain in "${DOMAINS[@]}"; do
    echo ""
    echo "--- $domain ---"
    for dns in "${DNS_SERVERS[@]}"; do
        result=$(dig @$dns +short +time=3 +tries=1 "$domain" 2>/dev/null || echo "TIMEOUT")
        printf "  %-15s → %s\n" "$dns" "$result"
    done
done

echo ""
echo "============================================"
echo "  Check completed"
echo "============================================"
SCRIPT

chmod +x dns-check.sh
./dns-check.sh
```

### Lab 2: iptables 规则配置

**目标**：配置 iptables 防火墙规则。

> **警告**：以下操作会影响网络连接。请确保 SSH 连接不断，操作前先备份规则。

```bash
# ===== 准备 =====
# 备份当前规则
iptables-save > /tmp/iptables-backup.rules

# 查看当前规则
iptables -L -n -v

# ===== 练习 1: 基本规则 =====

# 1. 清空所有规则（小心！先确保有 SSH 规则）
iptables -F

# 2. 设置默认策略
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

# 3. 允许 loopback
iptables -A INPUT -i lo -j ACCEPT

# 4. 允许已建立的连接（重要！否则 SSH 会断）
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT

# 5. 允许 SSH
iptables -A INPUT -p tcp --dport 22 -j ACCEPT

# 6. 允许 HTTP/HTTPS
iptables -A INPUT -p tcp --dport 80 -j ACCEPT
iptables -A INPUT -p tcp --dport 443 -j ACCEPT

# 7. 允许 ping
iptables -A INPUT -p icmp --icmp-type echo-request -j ACCEPT

# 8. 查看规则
iptables -L -n -v --line-numbers

# ===== 练习 2: 测试规则 =====

# 从另一个终端测试
# ping 应该成功
ping <ECS_IP>

# HTTP 应该成功（如果有 web 服务）
curl http://<ECS_IP>

# SSH 应该成功
ssh root@<ECS_IP>

# 其他端口应该被拒绝
curl --connect-timeout 5 http://<ECS_IP>:8080   # 应该超时

# ===== 练习 3: 日志记录 =====

# 添加日志规则（放在最后）
iptables -A INPUT -j LOG --log-prefix "IPTABLES-DROP: " --log-level 4

# 触发一些被拒绝的连接
curl --connect-timeout 3 http://<ECS_IP>:3306   # MySQL 端口

# 查看日志
dmesg | grep IPTABLES-DROP | tail -5
# 或
journalctl -k | grep IPTABLES-DROP | tail -5

# ===== 练习 4: 限速规则 =====

# 限制 SSH 新连接速率
iptables -I INPUT -p tcp --dport 22 -m state --state NEW -m recent --set --name SSH
iptables -I INPUT -p tcp --dport 22 -m state --state NEW -m recent --update --name SSH --seconds 60 --hitcount 4 -j DROP

# 测试：快速建立多个 SSH 连接，第 5 个应该被拒绝

# ===== 练习 5: NAT 规则（了解） =====

# 查看 NAT 表
iptables -t nat -L -n

# 端口转发示例：将 8080 转发到内部 80
# iptables -t nat -A PREROUTING -p tcp --dport 8080 -j REDIRECT --to-port 80

# ===== 恢复规则 =====
# 如果出了问题，恢复备份
iptables-restore < /tmp/iptables-backup.rules
```

### Cloud-Lab: 规划 VPC 拓扑，配置 SLB 分发流量

**目标**：在阿里云上搭建完整的网络拓扑，使用 SLB 将流量分发到多台 ECS。

**架构图**：

```
                    用户
                     │
                     ▼
              ┌─── ALB ───┐
              │  (公网 IP)  │
              └──┬─────┬──┘
                 │     │
            ┌────┘     └────┐
            ▼               ▼
        ┌──────┐       ┌──────┐
        │ECS-1 │       │ECS-2 │
        │Web   │       │Web   │
        └──────┘       └──────┘
        可用区 H        可用区 I
        10.0.1.0/24    10.0.2.0/24
        └─────── VPC: 10.0.0.0/16 ──────┘
```

**Step 1: 创建 VPC 和交换机**

1. 登录 [VPC 控制台](https://vpc.console.aliyun.com/)
2. 创建 VPC：
   - 名称：`devops-learner-vpc`
   - IPv4 网段：`10.0.0.0/16`
3. 创建交换机（两个可用区）：
   - 交换机 1：
     - 名称：`vsw-web-h`
     - 可用区：杭州 可用区 H
     - 网段：`10.0.1.0/24`
   - 交换机 2：
     - 名称：`vsw-web-i`
     - 可用区：杭州 可用区 I
     - 网段：`10.0.2.0/24`

**Step 2: 创建安全组**

```bash
# 创建 Web 服务器安全组
aliyun ecs CreateSecurityGroup \
  --VpcId vpc-xxxxx \
  --SecurityGroupName "sg-web" \
  --Description "Web server security group"

# 添加入站规则
# HTTP
aliyun ecs AuthorizeSecurityGroup \
  --SecurityGroupId sg-xxxxx \
  --IpProtocol tcp --PortRange 80/80 \
  --SourceCidrIp 0.0.0.0/0 --Description "HTTP"

# HTTPS
aliyun ecs AuthorizeSecurityGroup \
  --SecurityGroupId sg-xxxxx \
  --IpProtocol tcp --PortRange 443/443 \
  --SourceCidrIp 0.0.0.0/0 --Description "HTTPS"

# SSH（限制为你的 IP）
aliyun ecs AuthorizeSecurityGroup \
  --SecurityGroupId sg-xxxxx \
  --IpProtocol tcp --PortRange 22/22 \
  --SourceCidrIp <你的IP>/32 --Description "SSH"

# 健康检查（来自 ALB 网段）
aliyun ecs AuthorizeSecurityGroup \
  --SecurityGroupId sg-xxxxx \
  --IpProtocol tcp --PortRange 80/80 \
  --SourceCidrIp 100.64.0.0/10 --Description "ALB Health Check"
```

**Step 3: 创建两台 ECS**

```bash
# ECS-1（可用区 H）
USER_DATA='#!/bin/bash
yum install -y nginx
cat > /usr/share/nginx/html/index.html << EOF
<!DOCTYPE html>
<html><body>
<h1>Hello from ECS-1 (Zone H)</h1>
<p>IP: $(hostname -I)</p>
</body></html>
EOF
systemctl enable --now nginx'

aliyun ecs CreateInstance \
  --RegionId cn-hangzhou \
  --InstanceType ecs.t6-c1m1.large \
  --ImageName "Alibaba Cloud Linux 3" \
  --SecurityGroupId sg-xxxxx \
  --VSwitchId vsw-xxxxx-h \
  --InstanceName "web-ecs-1" \
  --HostName "web-ecs-1" \
  --InternetMaxBandwidthOut 0 \
  --KeyPairName devops-learner \
  --UserData "$USER_DATA"

# ECS-2（可用区 I）— 类似，使用 vsw-xxxxx-i
```

**Step 4: 创建 ALB**

1. 登录 [ALB 控制台](https://slb.console.aliyun.com/alb)
2. 创建 ALB 实例：
   - 名称：`alb-devops`
   - VPC：`devops-learner-vpc`
   - 可用区：杭州 H + 杭州 I
   - 地址类型：公网
3. 创建服务器组：
   - 名称：`web-servers`
   - 协议：HTTP
   - 调度算法：加权轮询
   - 健康检查：HTTP GET /，期望 200
   - 添加 ECS-1 和 ECS-2（端口 80）
4. 创建监听器：
   - 协议：HTTP
   - 端口：80
   - 默认转发规则：转发到 `web-servers`

**Step 5: 验证**

```bash
# 获取 ALB 公网地址
ALB_ADDR="alb-xxxxx.cn-hangzhou.alb.aliyuncs.com"

# 多次请求，观察负载均衡
for i in $(seq 1 10); do
    curl -s http://$ALB_ADDR | grep "<h1>"
    sleep 1
done

# 预期输出（交替显示）：
# <h1>Hello from ECS-1 (Zone H)</h1>
# <h1>Hello from ECS-2 (Zone I)</h1>
# <h1>Hello from ECS-1 (Zone H)</h1>
# ...

# 查看响应头
curl -v http://$ALB_ADDR

# 测试健康检查
# 停止一台 ECS 的 nginx
ssh root@10.0.1.10 "systemctl stop nginx"
# 等待 30 秒（健康检查检测到不健康）
# 再次请求，应该只返回 ECS-2 的内容
curl -s http://$ALB_ADDR | grep "<h1>"

# 恢复
ssh root@10.0.1.10 "systemctl start nginx"
```

**Step 6: 清理**

```bash
# 删除 ALB
aliyun alb DeleteLoadBalancer --LoadBalancerId alb-xxxxx

# 删除 ECS
aliyun ecs DeleteInstance --InstanceId i-xxxxx --Force true
aliyun ecs DeleteInstance --InstanceId i-yyyyy --Force true

# 删除安全组
aliyun ecs DeleteSecurityGroup --SecurityGroupId sg-xxxxx

# 删除交换机
aliyun vpc DeleteVSwitch --VSwitchId vsw-xxxxx

# 删除 VPC
aliyun vpc DeleteVpc --VpcId vpc-xxxxx
```

> **省钱提示**：ALB 按使用量计费，学习完毕后及时释放。ECS 使用按量付费，释放后停止计费。

---

## 8. 本模块小结

恭喜你完成了网络基础模块！你学到了：

| 技能 | 核心概念 |
|------|---------|
| TCP/IP | 四层模型、TCP 三次握手/四次挥手、TCP vs UDP |
| DNS | 递归/迭代查询、记录类型、排查方法 |
| HTTP/HTTPS | 请求/响应格式、状态码、TLS 握手 |
| 防火墙 | iptables 规则、firewalld zone |
| 排查工具 | tcpdump、curl、dig、ss、ip、traceroute |
| 阿里云网络 | VPC 规划、安全组、SLB/ALB |

**网络排查口诀**：

```
网络不通不要慌，分层排查有方法：
  一层一层往上查，物理链路先确认
  IP 地址对不对，路由表里有没有
  DNS 解析通不通，防火墙挡没挡
  端口监听在不在，服务进程活没活
  抓包一看全明白，tcpdump 是神器
```

**下一步**：完成 [checkpoint.md](checkpoint.md) 自测。阶段一（基础筑基）全部完成！接下来进入阶段二：容器化与 CI/CD。
