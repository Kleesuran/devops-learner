# Module 03: Git 高级工作流

> 预计学习时间：4 天
>
> 本模块将你的 Git 技能从"会 add/commit/push"提升到"能在团队中高效协作"。你将深入理解 rebase vs merge、掌握分支管理策略、PR 工作流，以及 monorepo vs polyrepo 的架构选择。

## 目录

- [1. rebase vs merge](#1-rebase-vs-merge)
  - [1.1 merge 合并](#11-merge-合并)
  - [1.2 rebase 变基](#12-rebase-变基)
  - [1.3 何时用哪个](#13-何时用哪个)
  - [1.4 交互式 rebase](#14-交互式-rebase)
- [2. cherry-pick, reset, revert](#2-cherry-pick-reset-revert)
  - [2.1 cherry-pick](#21-cherry-pick)
  - [2.2 git reset](#22-git-reset)
  - [2.3 git revert](#23-git-revert)
  - [2.4 三者对比](#24-三者对比)
- [3. 分支管理策略](#3-分支管理策略)
  - [3.1 branch protection rules](#31-branch-protection-rules)
  - [3.2 Git Flow](#32-git-flow)
  - [3.3 GitHub Flow](#33-github-flow)
  - [3.4 Trunk-Based Development](#34-trunk-based-development)
- [4. PR/MR 工作流](#4-prmr-工作流)
  - [4.1 Feature Branch 工作流](#41-feature-branch-工作流)
  - [4.2 PR 编写规范](#42-pr-编写规范)
  - [4.3 Code Review 最佳实践](#43-code-review-最佳实践)
  - [4.4 合并策略](#44-合并策略)
- [5. monorepo vs polyrepo](#5-monorepo-vs-polyrepo)
  - [5.1 monorepo](#51-monorepo)
  - [5.2 polyrepo](#52-polyrepo)
  - [5.3 如何选择](#53-如何选择)
- [6. .gitignore 最佳实践](#6-gitignore-最佳实践)
- [7. 动手实验](#7-动手实验)
  - [Lab 1: 模拟团队协作 Git 工作流](#lab-1-模拟团队协作-git-工作流)
  - [Cloud-Lab: 配置 GitHub repo 与 branch protection](#cloud-lab-配置-github-repo-与-branch-protection)
- [8. 本模块小结](#8-本模块小结)

---

## 1. rebase vs merge

理解 rebase 和 merge 的区别是 Git 进阶的关键。它们都用于整合分支，但产生的提交历史完全不同。

### 1.1 merge 合并

`git merge` 将两个分支的历史合并，保留完整的分支历史。

```bash
# 场景：将 feature 分支合并到 main
git checkout main
git merge feature

# 如果 main 和 feature 都有新提交，会产生一个"合并提交"（merge commit）
# 历史形状：
#
# A---B---C---M   ← main (merge commit M)
#      \       /
#       D---E-F    ← feature

# 如果是 fast-forward（main 没有新提交），则直接移动指针
# A---B---C---D---E---F   ← main (no merge commit)
```

**merge 的优点**：
- 保留完整的分支历史（可以看到功能是在独立分支上开发的）
- 非破坏性操作（不修改已有提交）
- 适合公共分支（main, develop）

**merge 的缺点**：
- 大量合并提交使历史变得混乱（"地铁图"）
- 每次合并都产生额外的 merge commit

### 1.2 rebase 变基

`git rebase` 将一个分支的提交"重新播放"到另一个分支之上，产生线性历史。

```bash
# 场景：在 feature 分支上 rebase 到 main
git checkout feature
git rebase main

# 效果：feature 的提交被"移植"到 main 最新提交之后
#
# 之前：
# A---B---C         ← main
#      \
#       D---E---F   ← feature
#
# 之后：
# A---B---C---D'---E'---F'   ← feature
#
# D', E', F' 是新的提交（SHA 不同，但内容相同）
```

**rebase 的优点**：
- 产生干净的线性历史
- 方便阅读和 bisect（二分查找 bug）
- 没有多余的 merge commit

**rebase 的缺点**：
- 重写了提交历史（改变了 commit SHA）
- **绝对不能**对已推送到公共分支的提交执行 rebase
- 如果多人协作同一分支，rebase 会造成混乱

### 1.3 何时用哪个

```
黄金法则：
  ┌─────────────────────────────────────────────────────────────┐
  │  永远不要 rebase 已经推送到远程仓库且其他人可能基于它工作的提交 │
  └─────────────────────────────────────────────────────────────┘

推荐策略：
  - 个人 feature 分支 → rebase 到 main（保持线性）
  - feature 分支合入 main → 使用 merge（保留分支信息）或 squash merge
  - 公共分支（main, develop）→ 只做 merge，绝不 rebase

实际工作流（推荐）：
  1. 从 main 创建 feature 分支
  2. 在 feature 分支上开发，频繁 rebase main（同步最新代码）
  3. 开发完成，push 到远程
  4. 创建 PR，通过 squash merge 合入 main
```

```bash
# ===== 典型工作流 =====

# 1. 创建 feature 分支
git checkout main
git pull origin main
git checkout -b feature/user-auth

# 2. 开发中...
git add .
git commit -m "feat: add login form"
git add .
git commit -m "feat: add JWT authentication"

# 3. 同步 main 的最新更改（用 rebase）
git fetch origin
git rebase origin/main

# 4. 如果有冲突，解决后继续
# git add <resolved files>
# git rebase --continue

# 5. 推送到远程（首次需要 -u）
git push -u origin feature/user-auth

# 6. 如果 rebase 后需要 force push（因为历史被重写）
git push --force-with-lease    # 比 --force 更安全！
```

> **`--force-with-lease`** vs **`--force`**：
> - `--force`：无条件覆盖远程，可能丢失他人推送的提交
> - `--force-with-lease`：检查远程分支是否有你未看到的更新，有则拒绝（更安全）

### 1.4 交互式 rebase

交互式 rebase 让你在 rebase 时修改提交（合并、拆分、重排、修改消息）。

```bash
# 交互式 rebase 最近 5 个提交
git rebase -i HEAD~5

# 编辑器中显示：
# pick abc1234 feat: add login form
# pick def5678 feat: add JWT authentication
# pick ghi9012 fix: typo in login
# pick jkl3456 feat: add logout
# pick mno7890 fix: fix session handling

# 可以修改每行前面的命令：
# pick   — 保留提交
# reword — 保留提交但修改消息
# edit   — 暂停以修改提交内容
# squash — 合并到前一个提交（保留所有消息）
# fixup  — 合并到前一个提交（丢弃本提交的消息）
# drop   — 删除提交

# 示例：将 fix typo 合并到前一个提交
# pick abc1234 feat: add login form
# pick def5678 feat: add JWT authentication
# fixup ghi9012 fix: typo in login          ← 合并到 def5678
# pick jkl3456 feat: add logout
# fixup mno7890 fix: fix session handling   ← 合并到 jkl3456

# 结果：5 个提交变成 2 个干净的提交
# feat: add login form
# feat: add logout with session handling
```

**常用场景**：
- 合并 fixup 提交（开发过程中的小修复）
- 重排提交顺序
- 拆分大提交为多个小提交
- 清理提交消息

---

## 2. cherry-pick, reset, revert

这三个命令都涉及"移动"或"撤销"提交，但用途完全不同。

### 2.1 cherry-pick

`cherry-pick` 将特定提交从一个分支"摘"到当前分支。

```bash
# 场景：hotfix 分支上修复了一个 bug，想把修复应用到 develop 分支
git checkout develop
git cherry-pick abc1234              # 摘取提交 abc1234

# 摘取多个提交
git cherry-pick abc1234 def5678 ghi9012

# 摘取一个范围的提交
git cherry-pick abc1234..def5678     # 不包含 abc1234

# 保留原始作者信息（默认行为）
# 如果有冲突，解决后：
git cherry-pick --continue

# 放弃 cherry-pick
git cherry-pick --abort

# 不自动提交（只暂存更改）
git cherry-pick --no-commit abc1234
```

**典型使用场景**：
- 将 hotfix 应用到多个分支
- 只想要某个分支的个别提交
- 跨分支移植特定功能

### 2.2 git reset

`git reset` 移动当前分支的 HEAD 指针，可以撤销提交。

```bash
# 三种模式：
# --soft   : 移动 HEAD，保留暂存区和工作区
# --mixed  : 移动 HEAD，清空暂存区，保留工作区（默认）
# --hard   : 移动 HEAD，清空暂存区和工作区（危险！）

# 当前状态：
# A---B---C---D   ← HEAD (main)

# --soft：撤销提交，保留更改在暂存区
git reset --soft HEAD~1
# A---B---C         ← HEAD (main)
# 更改（D 的内容）仍在暂存区，可以重新提交

# --mixed（默认）：撤销提交和暂存，保留在工作区
git reset HEAD~1
# A---B---C         ← HEAD (main)
# 更改在工作区（未暂存），需要重新 add

# --hard：完全撤销（危险！更改丢失！）
git reset --hard HEAD~1
# A---B---C         ← HEAD (main)
# D 的更改完全丢失！

# ===== 常见用法 =====
# 撤销最后一次提交（保留更改）
git reset --soft HEAD~1             # 保留在暂存区
git reset HEAD~1                    # 保留在工作区

# 撤销所有暂存的文件
git reset                           # 等同 git reset HEAD

# 回退到某个提交
git reset --hard abc1234            # 危险！

# 回退到远程分支的状态
git reset --hard origin/main        # 丢弃所有本地提交
```

> **安全替代**：用 `git reset --soft HEAD~1` 代替 `--hard`，至少保留更改。

### 2.3 git revert

`git revert` 创建一个**新提交**来撤销指定提交的更改，不修改历史。

```bash
# 撤销某个提交（创建新的"反向"提交）
git revert abc1234

# 撤销最近的提交
git revert HEAD

# 撤销多个提交
git revert abc1234 def5678

# 撤销一个合并提交
git revert -m 1 merge_commit_hash   # -m 1 指定保留哪个父分支

# 不自动提交
git revert --no-commit abc1234
```

**revert vs reset**：

```
场景：想撤销提交 C

reset（修改历史）：
  之前：A---B---C   ← main
  之后：A---B         ← main（C 消失了）

revert（不修改历史）：
  之前：A---B---C       ← main
  之后：A---B---C---C'  ← main（C' 是 C 的反向操作）
```

### 2.4 三者对比

| 命令 | 作用 | 修改历史 | 安全性 | 使用场景 |
|------|------|---------|--------|---------|
| `cherry-pick` | 复制提交到其他分支 | 不修改原分支 | 安全 | 跨分支移植提交 |
| `reset` | 移动 HEAD，撤销提交 | 修改历史 | 本地安全，远程危险 | 撤销本地未推送的提交 |
| `revert` | 创建反向提交 | 不修改历史 | 安全 | 撤销已推送的提交 |

**选择指南**：

```
想撤销提交？
  ├─ 还没 push？ → git reset（本地安全）
  └─ 已经 push？
       ├─ 只有你用这个分支？ → git push --force-with-lease（谨慎）
       └─ 多人共享的分支？ → git revert（安全）

想把提交应用到其他分支？
  └─ git cherry-pick
```

---

## 3. 分支管理策略

### 3.1 branch protection rules

**Branch Protection**（分支保护）是 GitHub/GitLab 的功能，防止对重要分支的意外操作。

**GitHub 上配置**：Settings → Branches → Add branch protection rule

关键设置：

| 设置 | 说明 |
|------|------|
| Require a pull request before merging | 必须通过 PR 合并 |
| Require approvals | 要求至少 N 人 approve |
| Dismiss stale pull request approvals | 新提交后之前的 approve 失效 |
| Require status checks to pass | CI 检查必须通过 |
| Require branches to be up to date | 合并前必须与目标分支同步 |
| Include administrators | 管理员也受保护规则约束 |
| Restrict who can push | 限制谁可以推送到此分支 |
| Allow force pushes | 是否允许 force push（通常禁止） |
| Allow deletions | 是否允许删除分支 |

**推荐配置**：

```yaml
# main 分支保护
main:
  require_pr: true
  required_approvals: 1          # 至少 1 人 approve
  dismiss_stale_reviews: true    # 新 push 后需要重新 approve
  require_status_checks: true
  required_checks:
    - "CI / Build"
    - "CI / Test"
  require_up_to_date: true       # 必须与 main 同步
  allow_force_push: false        # 禁止 force push
  allow_deletion: false          # 禁止删除
  include_admins: true           # 管理员也受约束
```

### 3.2 Git Flow

Git Flow 是最经典的分支模型，适合有明确版本发布周期的项目。

```
main ─────────●───────────────────●──────────── 生产发布
               \                 /
                \               /
release/1.0 ──── ●───●───●─────/   发布准备分支
                  \
develop ──●───●───●───●───●───●───●─── 开发主线
           \       /       \       /
feature/    ●─●─●          ●─●
login       (合并回 develop)
```

**分支类型**：

| 分支 | 说明 | 生命周期 |
|------|------|---------|
| `main` | 生产环境代码，每个 tag 对应一个版本 | 永久 |
| `develop` | 开发主线，包含下个版本的代码 | 永久 |
| `feature/*` | 新功能开发，从 develop 分出，完成后合回 | 临时 |
| `release/*` | 发布准备，从 develop 分出，修复 bug 后合入 main 和 develop | 临时 |
| `hotfix/*` | 生产紧急修复，从 main 分出，完成后合入 main 和 develop | 临时 |

**适用场景**：有固定发布周期、需要维护多个版本的项目。
**不适用**：持续部署的 Web 应用（流程太重）。

### 3.3 GitHub Flow

GitHub Flow 更简单，适合持续部署的项目。

```
main ──●───●───●───●───●───●── 持续部署到生产
        \       \       \
feature  ●─●─●   ●─●─●   ●─●
          (PR merge)  (PR merge)
```

**核心规则**：
1. `main` 分支始终可部署
2. 从 `main` 创建描述性分支（`feature/user-auth`）
3. 在本地提交，定期推送到远程
4. 需要反馈或合并时创建 PR
5. PR 合并后（squash merge）立即部署
6. 从 `main` 删除已合并的分支

**适用场景**：Web 应用、SaaS、持续部署项目。
**DevOps 岗位推荐**：GitHub Flow 是最适合 DevOps 实践的分支模型。

### 3.4 Trunk-Based Development

主干开发是更极端的持续集成方式。

```
main ──●───●───●───●───●───●───●── 所有人在主干上开发
          \   /   \   /
short     ●─●     ●─●            短命分支（< 1 天）
```

**核心规则**：
1. 所有人直接在 `main`（或极短命分支）上开发
2. 分支存活时间不超过 1 天
3. 使用 feature flag 控制未完成的功能
4. 依赖强大的 CI 和自动化测试

**适用场景**：成熟团队、高测试覆盖率、有 feature flag 系统。

---

## 4. PR/MR 工作流

### 4.1 Feature Branch 工作流

```bash
# ===== 完整的 Feature Branch 工作流 =====

# 1. 同步 main
git checkout main
git pull --rebase origin main

# 2. 创建 feature 分支（使用描述性名称）
git checkout -b feature/123-user-authentication
# 命名规范：
#   feature/123-xxx    — 新功能（123 是 issue 号）
#   fix/456-xxx        — Bug 修复
#   refactor/789-xxx   — 重构
#   docs/update-readme  — 文档更新
#   chore/upgrade-deps  — 杂项维护

# 3. 开发并频繁提交
git add .
git commit -m "feat(auth): add login form component"

# 4. 定期同步 main（用 rebase）
git fetch origin
git rebase origin/main

# 5. 推送到远程
git push -u origin feature/123-user-authentication

# 6. 创建 Pull Request
# 在 GitHub 上创建 PR，或使用 CLI：
gh pr create --title "feat(auth): add user authentication" \
             --body "Closes #123" \
             --base main

# 7. 根据 review 反馈修改
git add .
git commit -m "fix(auth): address review comments"
git push                           # 不需要 -u 了

# 8. PR 合并后清理
git checkout main
git pull origin main
git branch -d feature/123-user-authentication    # 删除本地分支
```

### 4.2 PR 编写规范

好的 PR 描述能大幅提高 review 效率。

```markdown
## 概述
简要描述这个 PR 做了什么，为什么要做。

## 变更内容
- 添加了用户登录表单组件
- 实现了 JWT token 认证逻辑
- 添加了登录 API 端点 `/api/auth/login`

## 变更类型
- [x] 新功能（feat）
- [ ] Bug 修复（fix）
- [ ] 重构（refactor）
- [ ] 文档（docs）

## 测试
- [x] 单元测试通过
- [x] 手动测试登录流程
- [ ] 集成测试

## 截图/录屏
（如果是 UI 变更，附上截图）

## 关联 Issue
Closes #123

## 检查清单
- [x] 代码符合项目编码规范
- [x] 已添加必要的测试
- [x] 已更新相关文档
- [x] 没有引入新的 lint 警告
- [x] 自测通过
```

**PR 大小建议**：
- 理想大小：200-400 行变更
- 超过 500 行应考虑拆分
- 超过 1000 行的 PR review 质量显著下降

### 4.3 Code Review 最佳实践

**作为 Reviewer**：

```
Review 优先级：
  1. 正确性 — 代码是否做了它该做的事？
  2. 安全性 — 是否有安全隐患？
  3. 可维护性 — 其他人能否理解和修改？
  4. 性能   — 是否有明显性能问题？
  5. 风格   — 是否符合项目编码规范？（尽量自动化）

Review 评论规范：
  - 区分"必须修改"和"建议修改"
  - 使用 GitHub 的 suggestion 功能直接建议代码修改
  - 提问而非命令："这里是否考虑过 X 情况？"
  - 好的地方也要肯定

Review 时效：
  - 收到 review 请求后 24 小时内完成
  - 如果无法详细 review，至少确认大体方向
```

**作为 PR 作者**：

```
- 保持 PR 小而聚焦
- 写好 PR 描述和 commit message
- 及时回复 review 评论
- 大的改动先讨论设计，再写代码
- 自己先 review 一遍再提交
```

### 4.4 合并策略

GitHub 提供三种合并方式：

```bash
# 1. Create a merge commit（保留分支历史）
# A---B---C---M   ← main
#      \       /
#       D---E-F

# 2. Squash and merge（压缩为一个提交，推荐！）
# A---B---C---DEF   ← main（一个干净的提交）
#      \
#       D---E---F

# 3. Rebase and merge（线性历史，无 merge commit）
# A---B---C---D---E---F   ← main
```

**推荐**：
- 日常功能开发 → **Squash and merge**（main 历史干净）
- 重要的功能分支 → **Merge commit**（保留分支信息）
- 已经 rebase 干净的分支 → **Rebase and merge**

---

## 5. monorepo vs polyrepo

### 5.1 monorepo

**Monorepo**（单一仓库）：所有项目/服务在同一个 Git 仓库中。

```
my-company/
├── services/
│   ├── user-service/
│   ├── order-service/
│   └── payment-service/
├── frontend/
│   ├── web/
│   └── mobile/
├── shared/
│   ├── libs/
│   └── proto/
├── infra/
│   ├── terraform/
│   └── k8s/
└── README.md
```

**优点**：
- 原子变更：跨项目的修改在一个 PR 中完成
- 代码共享方便（shared 库直接引用）
- 统一的工具链和编码规范
- 更容易做全局重构

**缺点**：
- 仓库体积大，clone 和 CI 慢
- 需要专门的工具（如 Bazel、Nx、Turborepo）
- 权限管理困难（所有人能看到所有代码）
- Git 操作变慢

**知名用户**：Google、Meta、Microsoft、Uber

### 5.2 polyrepo

**Polyrepo**（多仓库）：每个项目/服务有独立的 Git 仓库。

```
user-service/         ← 独立仓库
order-service/        ← 独立仓库
payment-service/      ← 独立仓库
frontend-web/         ← 独立仓库
frontend-mobile/      ← 独立仓库
infra-terraform/      ← 独立仓库
```

**优点**：
- 仓库小而快
- 权限独立管理
- CI/CD 简单（每个仓库独立流水线）
- 团队自主性强

**缺点**：
- 跨仓库变更困难（需要多个 PR）
- 代码共享需要发包或 submodule
- 工具链和规范可能不一致
- 依赖管理复杂

**知名用户**：大多数开源项目、Netflix

### 5.3 如何选择

| 因素 | Monorepo | Polyrepo |
|------|----------|----------|
| 团队规模 | 大型（50+ 人） | 中小型 |
| 服务数量 | 多且紧密关联 | 相对独立 |
| 发布节奏 | 统一发布 | 独立发布 |
| 代码共享 | 频繁 | 较少 |
| 工具链成熟度 | 需要 Bazel/Nx 等 | 标准工具即可 |
| CI/CD 复杂度 | 需要智能变更检测 | 简单直接 |

**DevOps 岗位建议**：
- 大多数中小公司用 **polyrepo**
- 如果有大量微服务且团队大，考虑 **monorepo**
- 折中方案：**monorepo 管理代码 + 独立仓库管理基础设施**

---

## 6. .gitignore 最佳实践

```bash
# ===== 通用 .gitignore 模板 =====

# 操作系统文件
.DS_Store
Thumbs.db
*.swp
*.swo
*~

# IDE 和编辑器
.idea/
.vscode/
*.sublime-project
*.sublime-workspace
*.iml

# 依赖目录（不提交依赖！）
node_modules/
vendor/
.venv/
venv/

# 构建产物
dist/
build/
out/
target/
*.o
*.pyc
__pycache__/

# 环境变量和密钥（绝对不能提交！）
.env
.env.local
.env.*.local
*.pem
*.key
credentials.json
secrets.yaml

# 日志文件
*.log
logs/

# 临时文件
tmp/
temp/
*.tmp

# 测试覆盖率
coverage/
.coverage
htmlcov/

# Docker
docker-compose.override.yml

# ===== 项目特定 =====
# Python
*.egg-info/
.eggs/
*.egg

# Java
*.class
*.jar
*.war

# Go
*.exe
*.test

# ===== 使用全局 gitignore =====
# 个人偏好（如 .DS_Store, .vscode）放在全局 gitignore 中
git config --global core.excludesFile ~/.gitignore_global

cat >> ~/.gitignore_global << 'EOF'
.DS_Store
.vscode/
.idea/
*.swp
*.swo
EOF
```

**常见错误**：

```bash
# 错误 1: 提交了 node_modules
# 修复：
echo "node_modules/" >> .gitignore
git rm -r --cached node_modules/
git commit -m "chore: remove node_modules from tracking"

# 错误 2: .env 文件包含密钥被提交
# 修复：
echo ".env" >> .gitignore
git rm --cached .env
git commit -m "security: remove .env from tracking"
# 重要：如果密钥已暴露，必须立即轮换密钥！

# 错误 3: 已经跟踪的文件被加入 .gitignore 后不生效
# 原因：.gitignore 只影响未跟踪的文件
# 修复：先从跟踪中移除
git rm --cached <file>
```

---

## 7. 动手实验

### Lab 1: 模拟团队协作 Git 工作流

**目标**：模拟 3 人团队使用 Feature Branch + PR 工作流。

```bash
# ===== 准备：创建 bare 仓库作为远程 =====
mkdir -p /tmp/git-team-lab
cd /tmp/git-team-lab
git init --bare team-project.git

# ===== 开发者 A：初始化项目 =====
cd /tmp/git-team-lab
git clone team-project.git dev-a
cd dev-a

# 初始化项目
cat > README.md << 'EOF'
# Team Project
A collaborative Git workflow demo.
EOF

cat > app.py << 'EOF'
"""Main application"""

def main():
    print("Hello, Team!")

if __name__ == "__main__":
    main()
EOF

cat > .gitignore << 'EOF'
__pycache__/
*.pyc
.env
*.log
EOF

git add .
git commit -m "feat: initialize project"
git push origin main

# ===== 开发者 A：开发功能 =====
git checkout -b feature/add-calculator

cat > calculator.py << 'EOF'
"""Simple calculator module"""

def add(a, b):
    """Add two numbers"""
    return a + b

def subtract(a, b):
    """Subtract b from a"""
    return a - b

def multiply(a, b):
    """Multiply two numbers"""
    return a * b

def divide(a, b):
    """Divide a by b"""
    if b == 0:
        raise ValueError("Cannot divide by zero")
    return a / b
EOF

git add calculator.py
git commit -m "feat: add calculator module"

# 添加测试
cat > test_calculator.py << 'EOF'
"""Tests for calculator module"""
import unittest
from calculator import add, subtract, multiply, divide

class TestCalculator(unittest.TestCase):
    def test_add(self):
        self.assertEqual(add(2, 3), 5)
        self.assertEqual(add(-1, 1), 0)

    def test_subtract(self):
        self.assertEqual(subtract(5, 3), 2)

    def test_multiply(self):
        self.assertEqual(multiply(3, 4), 12)

    def test_divide(self):
        self.assertEqual(divide(10, 2), 5)
        with self.assertRaises(ValueError):
            divide(1, 0)

if __name__ == "__main__":
    unittest.main()
EOF

git add test_calculator.py
git commit -m "test: add calculator tests"

# 推送功能分支
git push -u origin feature/add-calculator

# ===== 开发者 B：同时开发另一个功能 =====
cd /tmp/git-team-lab
git clone team-project.git dev-b
cd dev-b

# 同步最新代码
git pull origin main

git checkout -b feature/add-greeter

cat > greeter.py << 'EOF'
"""Greeter module"""

def greet(name, greeting="Hello"):
    """Generate a greeting message"""
    return f"{greeting}, {name}!"

def greet_all(names, greeting="Hello"):
    """Greet multiple people"""
    return [greet(name, greeting) for name in names]
EOF

git add greeter.py
git commit -m "feat: add greeter module"
git push -u origin feature/add-greeter

# ===== 合并开发者 A 的功能（模拟 PR merge） =====
cd /tmp/git-team-lab/dev-a

# 先 rebase 到 main
git fetch origin
git rebase origin/main

# 模拟 squash merge（在 bare repo 上操作）
cd /tmp/git-team-lab
git clone team-project.git merge-agent
cd merge-agent

# 合并 feature/add-calculator
git checkout main
git merge --no-ff feature/add-calculator -m "Merge: feat(add-calculator) - add calculator module (#1)"

# 合并 feature/add-greeter
git fetch origin
git merge --no-ff origin/feature/add-greeter -m "Merge: feat(add-greeter) - add greeter module (#2)"

git push origin main

# ===== 开发者 A 和 B 同步 =====
# 开发者 A
cd /tmp/git-team-lab/dev-a
git checkout main
git pull --rebase origin main
git log --oneline --graph -10
# 应看到两个 merge commit

# 开发者 B
cd /tmp/git-team-lab/dev-b
git checkout main
git pull --rebase origin main
git log --oneline --graph -10

# ===== 查看最终历史 =====
git log --oneline --graph --all
# 输出类似：
# *   Merge: feat(add-greeter) (#2)
# |\
# | * feat: add greeter module
# * |   Merge: feat(add-calculator) (#1)
# |\ \
# | |/
# |/|
# | * test: add calculator tests
# | * feat: add calculator module
# |/
# * feat: initialize project
```

### Cloud-Lab: 配置 GitHub repo 与 branch protection

**目标**：在 GitHub 上创建仓库，配置 branch protection rules。

**Step 1: 创建 GitHub 仓库**

```bash
# 使用 GitHub CLI
gh repo create devops-learner-lab \
    --public \
    --description "DevOps 学习实验室" \
    --clone

cd devops-learner-lab

# 初始化
cat > README.md << 'EOF'
# DevOps Learner Lab

Git workflow practice repository.

## Branch Protection Rules
- `main` branch requires PR with 1 approval
- CI checks must pass before merge
- Force push is disabled
EOF

git add README.md
git commit -m "docs: initialize repository"
git push -u origin main
```

**Step 2: 配置 Branch Protection**

在 GitHub 上操作：

1. 进入仓库 → Settings → Branches
2. 点击 "Add branch protection rule"
3. Branch name pattern: `main`
4. 勾选以下选项：
   - ✅ Require a pull request before merging
     - ✅ Require approvals: 1
     - ✅ Dismiss stale pull request approvals when new commits are pushed
   - ✅ Require status checks to pass before merging
     - ✅ Require branches to be up to date before merging
   - ✅ Do not allow force pushes
   - ✅ Do not allow deletions
   - ✅ Include administrators
5. 点击 "Create"

**Step 3: 配置 Required Status Checks**

1. 创建简单的 CI workflow：

```bash
mkdir -p .github/workflows
cat > .github/workflows/ci.yml << 'EOF'
name: CI

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Check file naming
        run: |
          # 检查是否有大写字母的文件名
          find . -name '*[A-Z]*' \
            -not -path './.git/*' \
            -not -path './.github/*' \
            -not -name 'README.md' \
            -not -name 'Dockerfile' \
            | grep . && echo "Found files with uppercase names" && exit 1 || exit 0

  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Validate repository structure
        run: |
          test -f README.md || (echo "README.md missing" && exit 1)
          echo "Repository structure valid"
EOF

git add .github/workflows/ci.yml
git commit -m "ci: add basic CI workflow"
git push origin main
```

2. 回到 Branch Protection 设置，添加 status check：
   - Search for status checks: `lint`, `validate`
   - 选中这两个 checks

**Step 4: 测试 Branch Protection**

```bash
# 尝试直接推送到 main（应该被拒绝）
echo "test" > test.txt
git add test.txt
git commit -m "test: direct push to main"
git push origin main
# 如果 branch protection 配置正确，直接 push 到 main 应该被阻止

# 正确的流程：通过 PR
git checkout -b feature/test-branch
git push -u origin feature/test-branch

# 在 GitHub 上创建 PR
gh pr create --title "Test branch protection" \
             --body "Testing branch protection rules" \
             --base main

# 查看 PR 状态
gh pr view

# 合并 PR（需要 approval 和 CI 通过）
# 在 GitHub 上操作或：
gh pr merge --squash
```

**Step 5: 配置 CODEOWNERS**

```bash
# 自动分配 reviewer
cat > .github/CODEOWNERS << 'EOF'
# 默认 owner
* @your-username

# 基础设施代码
/infra/ @your-username @infra-team

# 文档
/docs/ @your-username @docs-team
*.md @your-username
EOF

git add .github/CODEOWNERS
git commit -m "chore: add CODEOWNERS file"
git push origin main
```

---

## 8. 本模块小结

恭喜你完成了 Git 高级工作流模块！你学到了：

| 技能 | 核心概念 |
|------|---------|
| rebase vs merge | rebase 产生线性历史，merge 保留分支信息 |
| cherry-pick/reset/revert | 不同场景下的提交操作选择 |
| 分支策略 | Git Flow / GitHub Flow / Trunk-Based |
| PR 工作流 | Feature Branch → PR → Review → Merge |
| monorepo vs polyrepo | 根据团队规模和需求选择仓库策略 |
| .gitignore | 正确忽略文件，避免提交敏感信息 |

**Git 黄金法则**：

1. **不要 rebase 公共分支**（已推送到远程且他人基于其工作的提交）
2. **推送前用 `--force-with-lease`** 代替 `--force`
3. **保持 PR 小而聚焦**（200-400 行变更）
4. **写好 commit message**（feat/fix/docs 前缀 + 清晰的描述）
5. **永远不要提交密钥、密码、.env 文件**

**下一步**：完成 [checkpoint.md](checkpoint.md) 自测，通过后进入 Module 04: 网络基础。
