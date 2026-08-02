# Module 05: Docker 容器化 - 自测清单

## 容器基础

- [ ] 解释 Namespace、Cgroups、Union FS 各自的作用
- [ ] 说明容器和虚拟机的区别
- [ ] 解释 Docker 镜像的分层机制

## Dockerfile

- [ ] 编写一个包含多阶段构建的 Dockerfile
- [ ] 解释层缓存优化策略（先 COPY requirements.txt 再 COPY .）
- [ ] 编写 .dockerignore 文件
- [ ] 列出 5 个 Dockerfile 安全最佳实践
- [ ] 解释 COPY 和 ADD 的区别

## 容器网络

- [ ] 解释 bridge、host、none 三种网络模式
- [ ] 创建自定义 Docker 网络并让容器互通
- [ ] 解释容器间通过容器名通信的原理

## 容器存储

- [ ] 解释 Volume、Bind Mount、tmpfs 的区别
- [ ] 使用 Volume 持久化 MySQL 数据

## 阿里云 ACR

- [ ] 登录 ACR 并推送镜像
- [ ] 配置镜像安全扫描
- [ ] 解释镜像标签策略（为什么不用 latest）

## 实操题

1. 将一个 Go Web 应用打包为多阶段构建镜像，最终镜像 < 20MB
2. 创建自定义网络，运行 3 个容器互相通信
3. 推送镜像到 ACR，配置生命周期策略自动清理旧镜像
