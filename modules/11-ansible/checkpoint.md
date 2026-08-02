# Module 11: Ansible 配置管理 - 自测清单

> 学完本模块后，你应该能够独立回答以下问题并完成实操任务。

## 概念理解

- [ ] 1. Ansible 的架构是什么？Control Node 和 Managed Node 分别做什么？
- [ ] 2. Ansible 为什么被称为"无代理（Agentless）"？这有什么优势？
- [ ] 3. Ansible 和 Terraform 的区别是什么？它们如何配合使用？
- [ ] 4. 什么是 Inventory？静态 Inventory 和动态 Inventory 各适合什么场景？

## Inventory 与连接

- [ ] 5. 写一个 INI 格式的 Inventory，包含两个组（webservers、dbservers），每组 2 台主机，并设置组变量
- [ ] 6. `ansible_host`、`ansible_user`、`ansible_ssh_private_key_file` 分别是什么作用？
- [ ] 7. 如何验证 Inventory 配置是否正确？写出具体命令

## Ad-hoc 命令

- [ ] 8. 写出以下 Ad-hoc 命令：
  - 测试所有主机连通性
  - 在 webservers 组上安装 Nginx
  - 在所有主机上执行 `df -h`
  - 重启所有主机上的 Nginx 服务
- [ ] 9. `--become` 参数的作用是什么？什么时候需要使用？

## Playbook

- [ ] 10. Playbook 中 `tasks`、`handlers`、`vars`、`roles` 各是什么作用？
- [ ] 11. Handler 和普通 Task 有什么区别？Handler 什么时候会执行？
- [ ] 12. `register` 关键字做什么？写一个使用 register 的例子
- [ ] 13. 如何在 Playbook 中使用条件判断（`when`）？写一个根据操作系统执行不同任务的例子
- [ ] 14. `loop` 做什么？写一个循环安装多个软件包的例子
- [ ] 15. 如何处理 Playbook 中的错误？`ignore_errors`、`failed_when`、`retries` 分别做什么？

## Role

- [ ] 16. Ansible Role 的标准目录结构是什么？每个目录的作用是什么？
- [ ] 17. `defaults/main.yml` 和 `vars/main.yml` 的区别是什么？优先级哪个更高？
- [ ] 18. 如何从 Ansible Galaxy 安装社区 Role？写出 `requirements.yml` 的格式

## Template

- [ ] 19. Jinja2 模板中 `{{ variable }}` 和 `{% if condition %}` 分别做什么？
- [ ] 20. 写一个 Nginx 配置模板，使用变量控制端口和 server_name，包含条件判断（是否启用 SSL）

## 阿里云集成

- [ ] 21. 如何配置阿里云动态 Inventory？需要哪些环境变量？
- [ ] 22. 动态 Inventory 中 `keyed_groups` 的作用是什么？如何按标签分组？

## 实操能力

- [ ] 23. 能否编写一个完整的 Playbook，在多台 ECS 上部署 Nginx + Node Exporter？
- [ ] 24. 能否设计一个 Ansible 项目，包含 3 个以上 Role，使用动态 Inventory？
