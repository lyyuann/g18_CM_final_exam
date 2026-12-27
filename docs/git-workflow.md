# 项目协作与版本记录

## 角色分工与产出材料

| 角色 | 成员 | 主要职责 | 产出材料 |
| --- | --- | --- | --- |
| 应用开发 | 刘元美 | 编写 Spring Boot 初版，实现任务创建与查询接口。 | 任务服务初版源码 |
| 环境与构建 | 刘玉园 | 配置 Ubuntu 虚拟机和 Minikube 集群，修改应用代码并构建镜像。 | 应用代码修订记录、镜像构建记录 |
| 编排与部署 | 刘玉园 | 修订部署清单，联调双副本、H2 和存储卷，配置监控并排查采集故障。 | 部署清单、集群状态截图、监控面板 |
| 验证与测试 | 刘元美<br>刘玉园 | 刘元美梳理接口用例与预期结果。刘玉园在虚拟机中运行脚本，重建 H2 并回读任务。 | 用例表、21 项检查结果、任务 2881 回读截图 |
| 文档与答辩 | 刘元美<br>刘玉园 | 刘元美主笔实验报告、制作答辩 PPT。刘玉园整理实测证据，核对并修订报告。 | 实验报告、答辩 PPT、实验截图索引 |

## 合并记录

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
3. 推送功能分支，在 PR 中关联真实 Issue，说明验证步骤、结果和对应证据。
4. 由另一位组员审核，检查 CI 后合并。合并后核对 main 和运行记录。
