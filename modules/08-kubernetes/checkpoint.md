# Module 08: Kubernetes 核心 - 自测清单

## 架构

- [ ] 画出 K8s 架构图，标注 Control Plane 和 Worker Node 的组件
- [ ] 解释 API Server、etcd、Scheduler、Controller Manager 的作用
- [ ] 解释 kubelet 和 kube-proxy 的作用

## Pod

- [ ] 编写 Pod YAML，包含资源限制和健康检查
- [ ] 解释 livenessProbe 和 readinessProbe 的区别
- [ ] 解释 Sidecar 模式和 Init Container 的使用场景

## Deployment

- [ ] 编写 Deployment YAML，配置滚动更新策略
- [ ] 执行滚动更新、查看历史、回滚操作
- [ ] 解释 maxSurge 和 maxUnavailable 的含义

## Service

- [ ] 解释 ClusterIP、NodePort、LoadBalancer 三种 Service 类型
- [ ] 编写 Service YAML，将流量路由到 Pod
- [ ] 解释 Service 的 selector 如何关联 Pod

## Ingress

- [ ] 编写 Ingress 规则，实现基于路径的路由
- [ ] 配置 TLS 终止

## ConfigMap 和 Secret

- [ ] 创建 ConfigMap 和 Secret
- [ ] 通过环境变量和 Volume 两种方式注入到 Pod

## 存储

- [ ] 解释 PV、PVC、StorageClass 的关系
- [ ] 编写 PVC 并挂载到 Pod

## 调度与扩缩容

- [ ] 使用 nodeSelector 和 affinity 控制 Pod 调度
- [ ] 配置 HPA 基于 CPU 使用率自动扩缩

## RBAC

- [ ] 创建 ServiceAccount、Role、RoleBinding
- [ ] 解释 Role 和 ClusterRole 的区别

## 实操题

1. 在 kind 上部署 Web + API + DB 三服务应用，通过 Ingress 暴露
2. 配置 HPA，用压测工具验证自动扩容
3. 模拟 Pod 故障，验证 Deployment 自愈能力
