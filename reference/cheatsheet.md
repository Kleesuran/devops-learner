# 常用命令速查表

## Linux 系统管理

### 进程管理
```bash
ps aux                    # 查看所有进程
top                       # 实时进程监控
htop                      # 增强版 top（需安装）
kill -9 <PID>             # 强制终止进程
systemctl status <svc>    # 查看服务状态
systemctl restart <svc>   # 重启服务
journalctl -u <svc> -f    # 实时查看服务日志
```

### 文件与权限
```bash
chmod 755 <file>          # 设置权限
chown user:group <file>   # 修改所有者
find / -name "*.log" -size +100M  # 查找大文件
du -sh /*                 # 查看目录大小
lsof -i :80               # 查看端口占用
```

### 网络排查
```bash
ss -tlnp                  # 查看监听端口
curl -v https://example.com  # HTTP 请求调试
dig example.com           # DNS 查询
tcpdump -i eth0 port 80   # 抓包
ip addr show              # 查看网络接口
ping -c 4 example.com     # 连通性测试
traceroute example.com    # 路由追踪
```

### 存储管理
```bash
df -h                     # 查看磁盘使用
lsblk                     # 查看块设备
mount /dev/vdb /data      # 挂载磁盘
fdisk -l                  # 查看分区
```

## Docker

```bash
docker build -t myapp:v1 .           # 构建镜像
docker run -d -p 80:80 myapp:v1      # 运行容器
docker ps                              # 查看运行中的容器
docker logs <container_id>            # 查看日志
docker exec -it <container_id> bash   # 进入容器
docker compose up -d                   # 启动多容器
docker compose down                    # 停止并清理
docker system prune -a                 # 清理无用资源
```

## Kubernetes

```bash
kubectl get pods                       # 查看 Pod
kubectl get svc                        # 查看 Service
kubectl get all -n <namespace>         # 查看命名空间所有资源
kubectl describe pod <name>            # 查看 Pod 详情
kubectl logs <pod_name>                # 查看日志
kubectl logs -f <pod_name>             # 实时跟踪日志
kubectl exec -it <pod_name> -- bash    # 进入 Pod
kubectl apply -f <file.yaml>           # 应用配置
kubectl delete -f <file.yaml>          # 删除资源
kubectl rollout status deploy/<name>   # 查看部署状态
kubectl rollout undo deploy/<name>     # 回滚部署
kubectl scale deploy/<name> --replicas=3  # 扩缩容
kubectl top pods                       # 查看资源使用
```

## Terraform

```bash
terraform init                         # 初始化
terraform plan                         # 预览变更
terraform apply                        # 应用变更
terraform destroy                      # 销毁资源
terraform fmt                          # 格式化代码
terraform validate                     # 验证语法
terraform state list                   # 列出状态
terraform output                       # 查看输出
terraform workspace list               # 列出工作空间
```

## 阿里云 CLI

```bash
aliyun configure                       # 配置凭证
aliyun ecs DescribeInstances           # 查看 ECS 实例
aliyun ecs DescribeRegions             # 查看地域列表
aliyun vpc DescribeVpcs                # 查看 VPC
aliyun slb DescribeLoadBalancers       # 查看 SLB
aliyun cs DescribeClustersV1           # 查看 ACK 集群
aliyun oss ls                          # 列出 OSS Bucket
aliyun oss cp file.txt oss://bucket/   # 上传文件到 OSS
```

## Git

```bash
git status                             # 查看状态
git log --oneline --graph              # 查看提交历史
git diff                               # 查看变更
git stash / git stash pop              # 暂存/恢复变更
git rebase main                        # 变基到 main
git cherry-pick <commit>               # 挑选提交
git reset --soft HEAD~1                # 撤销最近提交（保留变更）
```

## Prometheus / PromQL

```promql
# CPU 使用率
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# 内存使用率
(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100

# Pod 重启次数
kube_pod_container_status_restarts_total

# HTTP 请求速率
rate(http_requests_total[5m])
```

## 下一步

- 术语对照 → [glossary.md](glossary.md)
- 问题排查 → [troubleshooting.md](troubleshooting.md)
