# Module 10: Terraform IaC - 自测清单

> 学完本模块后，你应该能够独立回答以下问题并完成实操任务。

## 概念理解

- [ ] 1. 什么是 IaC（Infrastructure as Code）？相比手动在控制台操作，IaC 有哪些优势？（至少说出 5 个）
- [ ] 2. Terraform 和 Ansible 的区别是什么？各自适合什么场景？
- [ ] 3. 解释 HCL 中 Block、Argument、Expression 的含义，各举一个例子
- [ ] 4. Provider 的作用是什么？alicloud provider 有哪些认证方式？
- [ ] 5. Resource 和 Data Source 的区别是什么？什么场景下用 Data Source？
- [ ] 6. Resource 中 Required、Optional、Computed 三种参数类型有什么区别？

## 变量与输出

- [ ] 7. Terraform 变量有哪些数据类型？请为每种类型写一个示例
- [ ] 8. 如何给变量设置验证规则（validation）？写一个限制 `environment` 只能是 dev/staging/prod 的例子
- [ ] 9. `sensitive = true` 的作用是什么？在哪些场景下必须使用？
- [ ] 10. 变量赋值的优先级从高到低是什么？`terraform.tfvars` 和 `*.auto.tfvars` 有什么区别？
- [ ] 11. Output 的 `sensitive` 参数有什么作用？如何查看敏感输出值？

## 模块与 State

- [ ] 12. 什么是 Terraform Module？Root Module 和 Child Module 有什么区别？
- [ ] 13. 模块的 `source` 参数支持哪些来源？（本地、Git、Registry）
- [ ] 14. Terraform State 的作用是什么？为什么团队协作不能用本地 State？
- [ ] 15. 如何配置远程 State 存储到阿里云 OSS？State Locking 的作用是什么？
- [ ] 16. `terraform state list`、`terraform state show`、`terraform state mv` 分别做什么？

## 实操能力

- [ ] 17. 能否从零用 Terraform 创建一个 VPC + VSwitch + 安全组 + ECS 的完整环境？
- [ ] 18. 能否使用 Workspace 管理 dev/staging/prod 三个环境，并为每个环境设置不同的实例规格和数量？
- [ ] 19. 能否将已有的阿里云资源（如手动创建的 ECS）通过 `terraform import` 导入 State？
- [ ] 20. 能否设计一个合理的 Terraform 项目目录结构，包含模块划分、环境隔离、.gitignore 配置？

## 挑战题

- [ ] 21. 解释 `terraform plan` 输出中 `+`、`-`、`~`、`-/+` 的含义
- [ ] 22. `count` 和 `for_each` 的区别是什么？各自适合什么场景？
- [ ] 23. 什么是 Terraform Drift？如何检测和解决？
- [ ] 24. 如何在 CI/CD 流水线中集成 Terraform？（提示：`terraform plan` 输出 + PR 审查）
