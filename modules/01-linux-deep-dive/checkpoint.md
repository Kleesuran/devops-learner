# Module 01: Linux 进阶 — 自测清单

> 学完本模块后，逐项检查自己是否掌握。如果某项不确定，回到 README.md 复习对应章节。
>
> 评分标准：
> - ✅ 完全掌握：能独立操作并解释原理
> - ⚠️ 基本了解：知道怎么做但需要查文档
> - ❌ 不了解：需要重新学习

---

## systemd 服务管理

- [ ] 1. 能解释 systemd 相比 SysVinit 的三个核心优势
- [ ] 2. 列举至少 4 种 systemd unit 类型（service, socket, target, timer, mount, path）
- [ ] 3. 能使用 `systemctl` 完成服务的 start/stop/restart/enable/disable 操作
- [ ] 4. 能解读 `systemctl status` 的输出（Loaded, Active, Process, Main PID, CGroup）
- [ ] 5. 能编写一个完整的 service unit file，包含 [Unit]、[Service]、[Install] 三个段
- [ ] 6. 理解 `After=` 和 `Requires=` 的区别（顺序 vs 依赖）
- [ ] 7. 知道修改 unit file 后需要执行 `systemctl daemon-reload`
- [ ] 8. 能解释 `multi-user.target` 和 `graphical.target` 的区别，服务器通常用哪个

## 用户与权限体系

- [ ] 9. 能解释 `/etc/passwd` 和 `/etc/shadow` 的格式和区别
- [ ] 10. 能使用 `useradd` 创建用户并指定 UID、组、Shell
- [ ] 11. 理解 rwx 权限对文件和目录的不同含义
- [ ] 12. 能使用数字方式和符号方式修改文件权限（chmod）
- [ ] 13. 理解 SUID、SGID、Sticky bit 的作用和设置方法
- [ ] 14. 能使用 ACL（setfacl/getfacl）为特定用户设置独立权限
- [ ] 15. 能正确配置 sudoers（使用 `/etc/sudoers.d/` 独立文件，`visudo -c` 验证）
- [ ] 16. 能解释 PAM 的四个管理阶段（auth, account, password, session）

## 存储管理

- [ ] 17. 能使用 `lsblk` 和 `fdisk -l` 查看磁盘和分区信息
- [ ] 18. 能使用 `fdisk` 创建新分区
- [ ] 19. 理解 ext4 和 xfs 文件系统的区别和适用场景
- [ ] 20. 能正确配置 `/etc/fstab` 实现永久挂载，知道用 `mount -a` 测试
- [ ] 21. 能解释 LVM 的 PV、VG、LV 三层结构及其优势
- [ ] 22. 能完成 LVM 的创建流程（pvcreate → vgcreate → lvcreate → mkfs → mount）
- [ ] 23. 知道如何在线扩展 LVM 逻辑卷和文件系统（lvextend + xfs_growfs/resize2fs）

## 进程管理与性能排查

- [ ] 24. 能使用 `ps aux` 查看进程，并解释 %CPU 和 %MEM 的含义
- [ ] 25. 能解读 `top` 输出中的 load average、us/sy/wa/id 指标
- [ ] 26. 知道 load average 的正常范围（不超过 CPU 核数）
- [ ] 27. 能使用 `vmstat` 和 `iostat` 排查 CPU、内存、磁盘瓶颈
- [ ] 28. 理解 SIGTERM 和 SIGKILL 的区别（可捕获 vs 不可捕获）
- [ ] 29. 能使用 `nice`/`renice` 调整进程优先级

## 日志系统

- [ ] 30. 能列举 `/var/log/` 下的主要日志文件（messages, secure, cron）
- [ ] 31. 能使用 `journalctl` 按服务、时间、级别过滤日志
- [ ] 32. 能编写 logrotate 配置实现日志轮转（daily, rotate, compress, postrotate）
- [ ] 33. 理解日志轮转后为什么需要通知应用重新打开日志文件

## 阿里云 ECS

- [ ] 34. 能在阿里云控制台创建 ECS 实例（选择规格、镜像、安全组）
- [ ] 35. 能生成 SSH 密钥对并配置到 ECS 实现免密登录
- [ ] 36. 能配置安全组规则（开放 SSH/HTTP/HTTPS，限制 SSH 来源 IP）
- [ ] 37. 知道按量付费 ECS 停机后仍计费，需要释放实例才停止计费

---

## 自测评分

| 通过数 | 评级 | 建议 |
|--------|------|------|
| 33-37 | 🟢 优秀 | 基础扎实，可以进入下一模块 |
| 25-32 | 🟡 良好 | 复习标记为 ⚠️ 的项目后进入下一模块 |
| 15-24 | 🟠 一般 | 建议重做 Labs 并复习薄弱章节 |
| < 15 | 🔴 不足 | 建议重新学习本模块，重点动手实践 |
