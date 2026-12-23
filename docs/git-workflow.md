# Git 协作工作流规范

> 依据《云计算技术》期末综合实践作业任务书"分支提交规则"制定。本组仓库为 GitHub 私有仓库，全体组员及授课教师为协作者。

## 1. 分支模型与命名规范

| 分支 | 用途 | 命名格式 | 示例 |
|------|------|----------|------|
| `main` | 受保护主分支，仅经 PR 合并 | — | — |
| 功能分支 | 承载一个功能模块的开发 | `feat/姓名-模块` | `feat/刘玉园-persistence` |
| 修复分支 | 承载缺陷修复 | `fix/姓名-模块` | `fix/刘玉园-grafana-nodeport` |

**规则**：其他成员禁止直接向 `main` 分支推送代码，全部改动经由功能分支提交 PR 并组员审核后合并。

## 2. 标准工作流

```bash
# 1. 同步最新 main
git checkout main && git pull origin main

# 2. 拉取功能分支
git checkout -b feat/刘玉园-persistence

# 3. 开发并分次提交（每分支 ≥3 次有意义提交，按开发节奏分布，禁止最后一次性上传）
git add <files>
git commit -m "feat(persistence): 新增 h2-server 存储编排清单"

# 4. 推送并创建 PR（PR 关联对应 Issue 编号）
git push -u origin feat/刘玉园-persistence
# 在 GitHub 网页创建 PR → 组员审核 → 合并

# 5. 合并后删除远程分支
git branch -d feat/刘玉园-persistence
git push origin --delete feat/刘玉园-persistence
```

## 3. Commit 信息规范

格式：`类型(范围): 简述`，类型取值：

| 类型 | 含义 | 示例 |
|------|------|------|
| feat | 新功能 | `feat(persistence): ConfigMap DB_URL 切换为 H2 TCP 模式` |
| fix | 缺陷修复 | `fix(monitoring): 修复 Grafana Service nodePorts 非法字段` |
| docs | 文档 | `docs: 新增验证用例表 test-cases.md` |
| test | 测试 | `test: 新增 TaskController 集成测试 12 用例` |
| chore | 构建/杂项 | `chore: 新增 .gitignore 排除构建产物` |

要求：提交信息基本可读，避免 `update`、`修改` 等无意义表述；涉及 Issue 时在正文加 `Closes #N`。

## 4. PR 规范

- PR 描述使用仓库模板（`.github/pull_request_template.md`）：变更摘要（关联 Issue/FR）、改动文件清单、验证结果、自查清单；
- 每个功能分支 **≥3 次有意义提交**且时间跨度真实（按开发节奏分布，禁止一次性上传全部文件）；
- 由另一名组员审核（review）后合并，main 分支已启用保护规则（Require pull request before merging、禁止 force push）。

## 5. Issue 划分与关联示例

每个功能模块至少 1 个 Issue，PR 关联对应 Issue 编号（`Closes #N`）：

| Issue | 主题 | 承载分支 | 关联需求 |
|-------|------|----------|----------|
| #1 | 修复 Grafana Service NodePort 非法字段 | fix/刘玉园-grafana-nodeport | FR-03 |
| #2 | 应用数据持久化与验证修正 | feat/刘玉园-persistence | FR-01/02 |
| #3 | 敏感信息治理与容器安全强化 | feat/刘玉园-security | FR-04/05 |
| #4 | 补充单元测试 | feat/刘玉园-unit-tests | FR-06 |
| #5 | 仓库结构与 Git 规范建设 | feat/刘玉园-repo-structure | FR-07/08 |
| #6 | 验证补强（HPA/版本观测/verify 增强） | feat/刘玉园-verification | FR-09~12 |
| #7 | CI 流水线 | feat/刘玉园-ci | FR-13 |

## 6. 凭据与敏感信息声明

- 仓库**不提交**任何明文或 base64 编码的真实凭据；真实 Secret 由 `scripts/create-secret.sh` 在部署时交互生成（不入 Git）；
- 仓库中出现的演示凭据（如 Grafana 初始密码）**仅用于本地演示环境**，由部署者通过 create-secret.sh 自行设置；
- 仓库不提交缓存文件、IDE 配置、数据集、视频等大体积文件（见 `.gitignore`）。