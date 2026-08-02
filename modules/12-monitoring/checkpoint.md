# Module 12: 监控体系 - 自测清单

> 学完本模块后，你应该能够独立回答以下问题并完成实操任务。

## 概念理解

- [ ] 1. 可观测性的三大支柱是什么？各自解决什么问题？
- [ ] 2. Metrics 和 Logs 的区别是什么？什么场景下用 Metrics，什么场景下用 Logs？
- [ ] 3. 什么是 SLI、SLO、SLA？它们之间的关系是什么？
- [ ] 4. 什么是错误预算（Error Budget）？当错误预算耗尽时应该怎么做？

## Prometheus

- [ ] 5. Prometheus 的 Pull 模式和 Push 模式有什么区别？为什么 Prometheus 默认使用 Pull？
- [ ] 6. Prometheus 架构中 Server、Exporter、Pushgateway、Alertmanager 各自的作用是什么？
- [ ] 7. 列出 5 个常用 Exporter 及其监控目标
- [ ] 8. 时间序列数据由哪些部分组成？写一个具体的 metric 示例

## PromQL

- [ ] 9. 写出以下 PromQL 查询：
  - CPU 使用率（百分比）
  - 内存使用率
  - 磁盘使用率
  - 网络接收速率
- [ ] 10. `rate()` 和 `irate()` 的区别是什么？什么时候用哪个？
- [ ] 11. `sum by (job)` 和 `sum without (instance)` 有什么区别？
- [ ] 12. 如何用 PromQL 计算 P99 响应时间？
- [ ] 13. `predict_linear()` 做什么？写一个预测磁盘将在 4 小时后用完的查询

## Grafana

- [ ] 14. Grafana 中 Data Source、Panel、Variable、Annotation 分别是什么？
- [ ] 15. 如何导入社区 Dashboard？列出 3 个常用的 Dashboard ID
- [ ] 16. 设计一个服务器监控 Dashboard，应该包含哪些 Panel？

## 告警

- [ ] 17. 告警的三种状态（Inactive、Pending、Firing）分别代表什么？
- [ ] 18. Alertmanager 的 `route` 中 `group_by`、`group_wait`、`repeat_interval` 分别做什么？
- [ ] 19. 什么是告警抑制（Inhibit）？写一个场景说明
- [ ] 20. 如何配置 Prometheus 告警发送到钉钉？

## 阿里云集成

- [ ] 21. CloudMonitor 和自建 Prometheus 的区别是什么？各自适合什么场景？
- [ ] 22. ARMS Prometheus 托管版相比自建有什么优势？

## 实操能力

- [ ] 23. 能否使用 Helm 在 ACK 集群上部署 Prometheus + Grafana + Alertmanager？
- [ ] 24. 能否编写自定义告警规则（PrometheusRule CRD）并验证告警触发？
- [ ] 25. 能否配置 CloudMonitor 告警 + 钉钉通知？
