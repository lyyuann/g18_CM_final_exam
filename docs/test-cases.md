# 测试用例与执行记录

Ubuntu 24.04 单节点 H2 实验。TC 是仓库测试编号，报告 T01–T10 按场景合并。verify.sh 的 21 项检查仅对应部分用例。截图 03–06、08 为前期记录，未将选做或反向测试计入本轮通过数。

| 编号 | 检查 | 前提 | 操作 | 预期 | 实际记录 | 图 |
|---|---|---|---|---|---|---|
| TC-01 | Namespace 存在 | 部署后 | `kubectl get ns task-service` | NAME 列表含 task-service | 命名空间存在 | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-02 | Deployment 就绪 | deploy.sh 完成 | `kubectl get deploy task-service -n task-service` | readyReplicas ≥ 2 | 两个副本就绪 | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-03 | Service 存在 | deploy.sh 完成 | `kubectl get svc task-service -n task-service` | ClusterIP 类型 Service | ClusterIP，80/TCP | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-04 | HPA 已创建 | deploy.sh 完成 | `kubectl get hpa task-service-hpa -n task-service` | 2–5 副本，CPU 目标 70% | 2–5 副本，CPU 单指标 70% | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-05 | Prometheus 运行 | 监控栈部署 | `kubectl get pod -l app=prometheus -n task-service` | Running | Running | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-06 | Grafana 运行 | 监控栈部署 | `kubectl get pod -l app=grafana -n task-service` | Running | Running | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-07 | kube-state-metrics 运行 | 监控栈部署 | `kubectl get pod -l app=kube-state-metrics -n task-service` | Running | Running | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-08 | API 根路径可达 | 应用 Ready | `curl http://<svc>/` | 返回 service/version/status | HTTP 200，版本 1.0.0 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-09 | Prometheus 指标端点 | 应用 Ready | `curl http://<svc>/actuator/prometheus` | 指标文本包含 HELP 或 TYPE | 返回 HELP、TYPE 及样本 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-10 | Health 端点 | 应用 Ready | `curl http://<svc>/actuator/health` | {"status":"UP"} | 健康检查通过 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-11 | CRUD 创建+查询 | 应用 Ready | 按下方 JSON 请求创建并查询 | 201 + title 回显，列表可见 | HTTP 201，手工创建任务 2883，列表返回 JSON | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-12 | PVC 已绑定(Bound) | deploy.sh 完成 | `kubectl get pvc task-db-data -n task-service` | STATUS=Bound，1Gi | Bound，1 Gi | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-13 | h2-server 数据库运行 | deploy.sh 完成 | `kubectl get pod -l app=h2-server -n task-service` | Running + Ready | 1/1 Running | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-14 | securityContext 生效 | deploy.sh 完成 | `kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.securityContext}'` | runAsNonRoot=true, runAsUser=1000 | runAsNonRoot 检查通过，UID 1000 为清单配置 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-15 | Secret 被 Deployment 引用 | create-secret.sh 已运行 | kubectl get deploy task-service -n task-service -o yaml | envFrom 含 task-service-secrets | Secret 引用检查通过 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-16 | HPA 指标就绪 | metrics-server 就绪 | `kubectl get hpa task-service-hpa -n task-service` | TARGETS 非 unknown（如 5%/70%） | 5% / 70% | [13](../assets/screenshot/13-K8s部署状态.png) |
| TC-17 | 版本端点可辨识 | 应用 Ready（build-info） | `curl http://<svc>/actuator/info` | 返回 {"build":{"version":"1.0.0"}} | 版本字段可读取 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-18 | 持久化正向验证 | 全量部署完成 | `bash verify.sh`（持久化段） | Pod 删除重建后标记数据仍存在，PASS | 应用 Pod 替换后标记可读 | [02](../assets/screenshot/02-verify全项PASS.png) |
| TC-19 | 持久化反向验证 | 人为回退 DB_URL 为 mem 模式后 apply | `bash verify.sh`（持久化段） | 该段必须 FAIL（验证脚本有效性） | 未执行，仅限隔离环境 | — |
| TC-20 | Pod 删除自动重建 | 全量部署完成 | `bash fault-test.sh`（场景1） | Pod 重建，Service 全程可用 | 前期记录见图，未量化中断时长 | [03](../assets/screenshot/03-fault-test场景1-2-自愈与OOM.png) |
| TC-21 | OOMKill 自愈 | 全量部署完成 | `bash fault-test.sh`（场景2） | OOMKilled + restartCount 增长 | 前期 OOM 演示见图 | [03](../assets/screenshot/03-fault-test场景1-2-自愈与OOM.png) |
| TC-22 | 滚动更新版本可辨识 | 全量部署完成 | `bash fault-test.sh`（场景3） | 输出"更新前 1.0.0 → 更新后 1.1.0" | 前期更新对比见图 | [04](../assets/screenshot/04-滚动更新版本对比.png) |
| TC-23 | 回滚版本恢复 | 场景3 完成 | `bash fault-test.sh`（场景4） | 回滚后版本恢复 1.0.0（闭环） | 前期回滚结果见图 | [05](../assets/screenshot/05-回滚版本恢复.png) |
| TC-24 | HPA 压测扩容 | 全量部署完成 | `bash hpa-test.sh` | 副本 2 → ≥3（CPU>70% 触发） | 前期扩容见图 | [06](../assets/screenshot/06-hpa扩容证据链.png) |
| TC-25 | HPA 负载回落缩容 | TC-24 完成 | hpa-test.sh 回缩段 | 300s 稳定窗后回缩至 2 | 前期回缩见图 | [08](../assets/screenshot/08-hpa回缩完成.png) |
| TC-26 | 单元测试全绿 | JDK 17 + Maven | `cd src && mvn test` | 15/15 通过，BUILD SUCCESS | 原本地记录：2026-12-23，JBR 21 通过 | — |
| TC-27 | 删 PVC 反向验证 | 专用测试环境 | 仅设计：隔离副本模拟声明缺失，禁止删除实验卷 | PVC 检查项 FAIL（验证后重新部署恢复） | 未执行，不操作现有数据卷 | — |
| TC-28 | H2 重建 | 已备份实验数据 | bash scripts/check-runtime.sh restart-db --confirm | 换 Pod，保留卷和任务 | 任务 2881 回读通过 | [09](../assets/screenshot/09-H2数据库重建.png) |
| TC-29 | 采集 | 服务就绪 | bash scripts/check-runtime.sh metrics | 两副本均有指标 | 7/7 UP，CPU 与内存各两条 | [14](../assets/screenshot/14-Prometheus采集状态.png) [11b](../assets/screenshot/11b-指标采集通过.png) |
| TC-30 | Grafana | 已加载面板 | 查看最近 15 分钟 | 两副本可区分 | 两组曲线均可见 | [07](../assets/screenshot/07-grafana面板.png) |

## 手工接口复核

按[首页](../readme.md)开启应用转发，表中 <svc> 代表 127.0.0.1:18089。下列 POST 会写入测试记录。

```bash
curl -i -H 'Content-Type: application/json' -d '{"title":"test-task","priority":1}' http://127.0.0.1:18089/api/tasks
curl -fsS http://127.0.0.1:18089/api/tasks
```

报告 T01 对应 TC-01–07、12–16；T02–04 对应 TC-08–11、17–18；T05–07 对应 TC-28–30；T08–09 对应 TC-22–25；T10 见[协作记录](git-workflow.md)。故障注入、压测与重建会改变运行状态，请分开执行。MySQL 切换及全新环境证书自动化仍需独立验证。
