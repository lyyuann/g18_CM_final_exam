## 变更摘要

<!-- 关联 Issue：Closes #N ｜ 关联需求：FR-XX -->
<!-- 一句话说清楚本 PR 做了什么、为什么这么做 -->

## 改动文件清单

-

## 验证结果

<!-- 附验证命令与关键输出（或截图）；VM 验证任务附终端输出 -->

```bash
# 例如：bash verify.sh 输出 X PASS / 0 FAIL
```

## 自查清单

- [ ] `mvn test` 通过（涉及 Java 代码改动时必填）
- [ ] 无硬编码凭据（`grep -ri "password\|secret" --include="*.yaml" k8s/` 无明文值）
- [ ] readme 与 docs/ 已同步更新
- [ ] commit 信息符合规范（feat/fix/docs/test/chore 前缀，见 docs/git-workflow.md）
- [ ] 本分支提交次数 ≥3 且提交信息可读