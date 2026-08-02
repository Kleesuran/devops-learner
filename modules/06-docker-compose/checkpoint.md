# Module 06: Docker Compose - 自测清单

## 基础

- [ ] 编写一个包含 3 个服务的 compose.yaml
- [ ] 使用 `docker compose up -d` 启动所有服务
- [ ] 解释 `docker compose down` 和 `docker compose down -v` 的区别

## 服务依赖

- [ ] 配置 depends_on 和 healthcheck 确保服务启动顺序
- [ ] 解释 `service_started` 和 `service_healthy` 的区别
- [ ] 编写 HTTP 和 TCP 健康检查

## 网络与环境变量

- [ ] 创建自定义网络，隔离前端和后端服务
- [ ] 使用 .env 文件管理环境变量
- [ ] 解释容器间通过服务名通信的原理

## 实战

- [ ] 搭建 Web + DB + Cache 的完整开发环境
- [ ] 配置 volume 实现源码热更新
- [ ] 配置日志轮转限制日志大小
