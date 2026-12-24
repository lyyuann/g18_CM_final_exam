# Git 协作工作流规范

> 依据《云计算技术》期末综合实践作业任务书"分支提交规则"制定。本组仓库为 GitHub 私有仓库，全体组员及授课教师为协作者。

## 1. 分支模型与命名规范

| 分支 | 用途 | 命名格式 | 本组实际分支 |
|------|------|----------|--------------|
| `main` | 受保护主分支，仅经 PR 合并 | — | `main` |
| 功能分支 | 承载组员对项目模块的开发 | `feat/姓名-模块` | `feat/刘玉园-SpringBoot后端容器化与运行监控` |

**规则**：其他成员禁止直接向 `main` 分支推送代码，全部改动经由功能分支提交 PR 并组员审核后合并。

## 2. 标准工作流

```bash
# 1. 同步最新 main
git checkout main && git pull origin main

# 2. 拉取功能分支（姓名-模块）
git checkout -b feat/刘玉园-SpringBoot后端容器化与运行监控

# 3. 开发并分次提交（多次有意义提交，按开发节奏分布，禁止最后一次性上传）
git add <files>
git commit -m "[持久化] 新增 h2-server 存储编排清单"

# 4. 推送并创建 PR（PR 关联对应 Issue 编号）
git push -u origin feat/刘玉园-SpringBoot后端容器化与运行监控
# 在 GitHub 网页创建 PR → 组员审核 → 合并
```

## 3. Commit 信息规范

格式：`[模块] 改动说明`（任务书要求），模块取值：

| 模块 | 覆盖内容 | 示例 |
|------|----------|------|
| [监控] | 监控栈相关改动 | `[监控] 修复 Grafana Service nodePorts 非法字段` |
| [持久化] | 存储层（PVC/h2-server/DB 配置） | `[持久化] DB_URL 切换为 H2 TCP 模式` |
| [安全] | 凭据治理/securityContext | `[安全] Grafana 密码改 Secret 文件注入` |
| [单元测试] | 测试代码 | `[单元测试] 新增 TaskController 集成测试 15 用例` |
| [验证] | verify/fault-test/hpa-test 脚本 | `[验证] HPA 双指标与扩缩容防抖配置` |
| [CI流水线] | GitHub Actions | `[CI流水线] 新增 CI 工作流` |
| [MySQL] | MySQL 选做方案 | `[MySQL] deploy.sh 双模式参数化` |
| [文档] | readme/docs | `[文档] 新增验证用例表` |
| [工程配置] | 构建/仓库配置 | `[工程配置] 新增 .gitignore` |

要求：提交信息可读、有意义，避免 `update`、`修改` 等无意义表述；涉及 Issue 时在正文加 `Closes #N`。

## 4. PR 规范

- PR 描述使用仓库模板（`.github/pull_request_template.md`）：变更摘要（关联 Issue/FR）、改动文件清单、验证结果、自查清单；
- 功能分支上保持**多次有意义提交**且时间跨度真实（按开发节奏分布，禁止一次性上传全部文件）；
- 由另一名组员审核（review）后合并，main 分支启用保护规则（Require pull request before merging、禁止 force push）。

## 5. Issue 划分与关联

使用 Issues 划分任务并指派负责人，PR 关联对应 Issue 编号（`Closes #N`）：

| Issue | 主题 | 指派 | 承载分支 | 关联需求 |
|-------|------|------|----------|----------|
| #1 | 修复 Grafana Service NodePort 非法字段 | 刘玉园 | feat/刘玉园-SpringBoot后端容器化与运行监控 | FR-03 |
| #2 | 应用数据持久化与验证修正 | 刘玉园 | 同上 | FR-01/02 |
| #3 | 敏感信息治理与容器安全强化 | 刘玉园 | 同上 | FR-04/05 |
| #4 | 补充单元测试 | 刘玉园 | 同上 | FR-06 |
| #5 | 仓库结构与 Git 规范建设 | 刘玉园 | 同上 | FR-07/08 |
| #6 | 验证补强（HPA/版本观测/verify 增强） | 刘玉园 | 同上 | FR-09~12 |
| #7 | CI 流水线 | 刘玉园 | 同上 | FR-13 |

## 6. 凭据与敏感信息声明

- 仓库**不提交**任何明文或 base64 编码的真实凭据；真实 Secret 由 `scripts/create-secret.sh` 在部署时交互生成（不入 Git）；
- 仓库中出现的演示凭据**仅用于本地演示环境**，由部署者通过 create-secret.sh 自行设置；
- 仓库不提交缓存文件、IDE 配置、数据集、模型、视频等大体积文件（见 `.gitignore`），必要素材以网盘链接形式在 readme 中说明。