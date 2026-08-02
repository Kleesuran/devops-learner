# 常见问题排查

## Linux

### SSH 连接失败

**现象**：`Connection refused` 或 `Connection timed out`

**排查步骤**：
1. 确认实例正在运行：`aliyun ecs DescribeInstances --Status Running`
2. 检查安全组是否开放 22 端口
3. 检查 SSH 服务状态：`systemctl status sshd`
4. 检查防火墙：`iptables -L -n | grep 22`
5. 查看 SSH 日志：`journalctl -u sshd --since "10 min ago"`

### 磁盘空间不足

**现象**：`No space left on device`

**排查步骤**：
```bash
df -h                          # 查看哪个分区满了
du -sh /var/log/*              # 找出大文件
journalctl --vacuum-size=100M  # 清理旧日志
docker system prune -a         # 清理 Docker 资源
```

### 内存不足 (OOM)

**现象**：进程被杀，`dmesg` 显示 `Out of memory`

**排查步骤**：
```bash
free -h                        # 查看内存使用
dmesg | grep -i oom            # 查看 OOM 记录
top                            # 找出内存大户
```

## Docker

### 镜像构建失败

**常见原因**：
- 基础镜像拉取超时 → 配置镜像加速器
- 依赖安装失败 → 检查网络或换源
- 多阶段构建 COPY 路径错误 → 检查 WORKDIR

```bash
# 配置 Docker 镜像加速器（阿里云）
# /etc/docker/daemon.json
{
  "registry-mirrors": ["https://<your-id>.mirror.aliyuncs.com"]
}
systemctl restart docker
```

### 容器无法启动

```bash
docker logs <container_id>     # 查看日志
docker inspect <container_id>  # 查看详细配置
docker events --filter container=<name>  # 查看事件
```

## Kubernetes

### Pod 处于 Pending 状态

**排查步骤**：
```bash
kubectl describe pod <name>    # 查看 Events 部分
# 常见原因：
# - Insufficient cpu/memory → 资源不足，调整 request 或扩容节点
# - no nodes available → 节点不可用
# - UnboundPersistentVolumeClaim → PVC 未绑定
```

### Pod 反复重启 (CrashLoopBackOff)

```bash
kubectl logs <pod> --previous  # 查看上次崩溃的日志
kubectl describe pod <pod>     # 查看退出码
# 退出码参考：
# 0   - 正常退出
# 1   - 应用错误
# 137 - 被 OOM Kill（内存超限）
# 143 - 收到 SIGTERM（正常终止）
```

### Service 无法访问

```bash
kubectl get endpoints <svc>    # 检查是否有后端 Pod
kubectl get pods -l app=<label>  # 确认 Pod 标签匹配
kubectl port-forward svc/<svc> 8080:80  # 本地测试转发
```

## Terraform

### State 锁定

**现象**：`Error acquiring the state lock`

**解决**：
```bash
# 确认没有其他人在操作
terraform force-unlock <LOCK_ID>  # 谨慎使用
```

### Provider 初始化失败

**常见原因**：
- 网络问题无法下载 provider → 使用国内镜像
- AccessKey 无效 → 检查凭证

```bash
# 配置 Terraform 插件国内镜像
export TF_PLUGIN_CACHE_DIR="$HOME/.terraform.d/plugin-cache"
```

## 阿里云

### ECS 无法 SSH 连接

1. 检查安全组入方向规则是否允许 22 端口
2. 检查实例是否绑定了公网 IP / EIP
3. 通过 VNC 控制台登录排查（控制台 → 实例 → 远程连接 → VNC）
4. 检查系统内部防火墙

### ACK 集群创建失败

- 检查 VPC 中是否有足够的可用 IP
- 检查 RAM 用户是否有 ACK 相关权限
- 检查服务关联角色是否已创建

### Terraform alicloud provider 认证失败

```bash
# 检查凭证
aliyun configure list

# 确认环境变量
export ALICLOUD_ACCESS_KEY="your-key"
export ALICLOUD_SECRET_KEY="your-secret"
export ALICLOUD_REGION="cn-hangzhou"
```

## 下一步

- 命令速查 → [cheatsheet.md](cheatsheet.md)
- 术语对照 → [glossary.md](glossary.md)
