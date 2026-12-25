# 项目协作与版本记录

刘玉园（lyyuann）负责后续代码修改及全部虚拟机操作，包括构建、部署、联调、故障排查和复测。刘元美负责初版开发、报告与答辩材料，参与后续代码修改。PR 发起账号只表示流程操作，分工以实际工作为准。

| 合并请求 | 内容 |
|---|---|
| [#8](https://github.com/lyyuann/g18_CM_final_exam/pull/8) | 容器化、监控和初期验证 |
| [#9](https://github.com/lyyuann/g18_CM_final_exam/pull/9) | 采集目标、平均响应时间和脚本修订 |
| [#10](https://github.com/lyyuann/g18_CM_final_exam/pull/10) | 容器采集、镜像更新与数据库验证 |
| [#11](https://github.com/lyyuann/g18_CM_final_exam/pull/11) | 现场修复与截图归档 |
| [#12](https://github.com/lyyuann/g18_CM_final_exam/pull/12) | 替换实验报告 |

[评审截图](../assets/screenshot/15-GitHub协作记录.png)覆盖 #8–#10。[CI 截图](../assets/screenshot/16-GitHubActions自动化检查.png)记录至 611064d。[PR #11 合并后的检查](https://github.com/lyyuann/g18_CM_final_exam/actions/runs/51769593475)对应 d9e9288。

## 日常流程

1. 在 [Issues](https://github.com/lyyuann/g18_CM_final_exam/issues) 记录任务和负责人。同步 main 后新建 feat/姓名-模块。
2. 按实际工作分次提交，消息使用「[模块] 改动说明」。提交前检查差异，排除密钥、证书、缓存和备份。
3. 推送功能分支，在 PR 中关联真实 Issue，说明验证步骤、结果和未覆盖范围。
4. 由另一位组员审核，检查 CI 后合并。合并后核对 main 和运行记录。
