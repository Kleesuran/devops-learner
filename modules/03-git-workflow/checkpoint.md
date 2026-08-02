# Module 03: Git 高级工作流 — 自测清单

> 学完本模块后，逐项检查自己是否掌握。如果某项不确定，回到 README.md 复习对应章节。
>
> 评分标准：
> - ✅ 完全掌握：能独立操作并解释原理
> - ⚠️ 基本了解：知道怎么做但需要查文档
> - ❌ 不了解：需要重新学习

---

## rebase vs merge

- [ ] 1. 能解释 merge 和 rebase 的核心区别（合并提交 vs 重写历史）
- [ ] 2. 知道 `git rebase` 会改变 commit 的 SHA 值，而 `git merge --no-ff` 不会
- [ ] 3. 理解"不要 rebase 公共分支"的原因和后果
- [ ] 4. 能使用 `git push --force-with-lease` 安全地强制推送
- [ ] 5. 能使用交互式 rebase（`git rebase -i`）合并、重排、修改提交

## cherry-pick, reset, revert

- [ ] 6. 能解释 cherry-pick 的使用场景（跨分支移植提交）
- [ ] 7. 理解 `git reset --soft`、`--mixed`、`--hard` 的区别
- [ ] 8. 知道 `git revert` 和 `git reset` 的核心区别（是否修改历史）
- [ ] 9. 能根据场景选择正确的命令（撤销本地提交用 reset，撤销远程提交用 revert）

## 分支管理策略

- [ ] 10. 能描述 Git Flow 的五种分支类型及其生命周期
- [ ] 11. 理解 GitHub Flow 的核心规则，知道它适合什么类型的项目
- [ ] 12. 能解释 branch protection rules 的关键配置项
- [ ] 13. 知道为什么 main 分支应该禁止 force push 和直接提交

## PR/MR 工作流

- [ ] 14. 能编写规范的 PR 描述（概述、变更内容、测试、关联 Issue）
- [ ] 15. 理解 Squash merge、Merge commit、Rebase merge 三种合并方式的区别
- [ ] 16. 知道理想的 PR 大小（200-400 行变更）
- [ ] 17. 能使用 Feature Branch 工作流完成从创建分支到合并的完整流程

## monorepo vs polyrepo

- [ ] 18. 能列举 monorepo 和 polyrepo 各自的优缺点
- [ ] 19. 能根据团队规模和项目特点选择合适的仓库策略

## .gitignore

- [ ] 20. 能编写完整的 .gitignore（涵盖 OS、IDE、依赖、构建产物、密钥）
- [ ] 21. 知道 `.gitignore` 只影响未跟踪的文件，已跟踪文件需要 `git rm --cached`
- [ ] 22. 理解全局 gitignore（`core.excludesFile`）的用途

---

## 自测评分

| 通过数 | 评级 | 建议 |
|--------|------|------|
| 19-22 | 🟢 优秀 | Git 工作流扎实，可以进入下一模块 |
| 14-18 | 🟡 良好 | 复习标记为 ⚠️ 的项目 |
| 8-13 | 🟠 一般 | 建议重做 Lab 1，动手实践团队协作流程 |
| < 8 | 🔴 不足 | 建议重新学习本模块，特别是 rebase vs merge |
