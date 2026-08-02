# Module 13: 日志体系 - 自测清单

> 学完本模块后，你应该能够独立回答以下问题并完成实操任务。

## 概念理解

- [ ] 1. 日志架构的完整流程是什么？（采集 -> 传输 -> 存储 -> 分析 -> 告警）
- [ ] 2. ELK Stack 中各组件的作用是什么？Elasticsearch、Logstash、Kibana 分别做什么？
- [ ] 3. 什么是结构化日志？相比非结构化日志有什么优势？
- [ ] 4. 日志级别有哪些？各适合什么场景？生产环境应该使用什么级别？

## 日志结构化

- [ ] 5. 写一条标准的 JSON 结构化日志，至少包含 timestamp、level、message、service、request_id 字段
- [ ] 6. 为什么日志中需要包含 request_id 和 trace_id？它们的作用是什么？
- [ ] 7. 如何将 Nginx 日志配置为 JSON 格式输出？写出 log_format 配置
- [ ] 8. 多行日志（如 Java 堆栈）在采集时如何处理？

## 日志采集

- [ ] 9. Filebeat、Fluentd、Logtail 的区别是什么？各自适合什么场景？
- [ ] 10. 在 Kubernetes 中采集日志有哪两种方式？各有什么优缺点？
- [ ] 11. Filebeat 的 multiline 配置做什么？如何配置匹配 Java 堆栈？

## 日志查询

- [ ] 12. 写出以下 Elasticsearch 查询：
  - 全文搜索包含 "timeout" 的日志
  - 查询 level=ERROR 且 service=order-service 的日志
  - 按服务统计错误数量（聚合查询）
- [ ] 13. Kibana KQL 查询语法中，如何写以下查询：
  - 状态码 500-599 的请求
  - 排除 DEBUG 级别的日志
  - 搜索 message 包含 "connection" 的日志

## 阿里云 SLS

- [ ] 14. SLS 中 Project、Logstore、索引的概念分别是什么？
- [ ] 15. SLS 的查询语法和分析语法（SQL）有什么区别？各写一个示例
- [ ] 16. 如何在 SLS 中计算 P99 响应时间？写出 SQL 查询
- [ ] 17. 如何配置 SLS 告警发送到钉钉？
- [ ] 18. SLS 日志投递到 OSS 的作用是什么？如何配置？
- [ ] 19. 如何在 ACK 集群中配置 SLS 日志采集？AliyunLogConfig CRD 怎么写？

## SLS vs ELK

- [ ] 20. SLS 和 ELK 各自的优缺点是什么？什么场景下选哪个？

## 实操能力

- [ ] 21. 能否搭建一套 ELK 环境，采集 Nginx 日志并查询分析？
- [ ] 22. 能否在 SLS 中编写 SQL 分析查询，统计错误率、P99 延迟？
- [ ] 23. 能否配置 SLS 告警规则，当错误率超过阈值时发送钉钉通知？
