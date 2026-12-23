# 验证用例表

> 与 verify.sh / fault-test.sh / hpa-test.sh / mvn test 检查项一一对应。
> 「实际结果」列在 Ubuntu 22.04 VM（2核4G，minikube）实测后填写。

| 编号 | 验证目标 | 前置条件 | 执行命令 | 预期结果 | 实际结果 | 关联需求/脚本 |
|------|----------|----------|----------|----------|----------|---------------|
| TC-01 | Namespace 存在 | setup.sh 完成 | `kubectl get ns task-service` | NAME 列表含 task-service | 待实测 | FR-07 / verify.sh |
| TC-02 | Deployment 就绪 | deploy.sh 完成 | `kubectl get deploy task-service -n task-service` | readyReplicas ≥ 2 | 待实测 | FR-01 / verify.sh |
| TC-03 | Service 存在 | deploy.sh 完成 | `kubectl get svc task-service -n task-service` | ClusterIP 类型 Service | 待实测 | FR-01 / verify.sh |
| TC-04 | HPA 已创建 | deploy.sh 完成 | `kubectl get hpa task-service-hpa -n task-service` | 2~5 副本，双指标 | 待实测 | FR-12 / verify.sh |
| TC-05 | Prometheus 运行 | 监控栈部署 | `kubectl get pod -l app=prometheus -n task-service` | Running | 待实测 | FR-01 / verify.sh |
| TC-06 | Grafana 运行 | 监控栈部署 | `kubectl get pod -l app=grafana -n task-service` | Running | 待实测 | FR-03 / verify.sh |
| TC-07 | kube-state-metrics 运行 | 监控栈部署 | `kubectl get pod -l app=kube-state-metrics -n task-service` | Running | 待实测 | FR-01 / verify.sh |
| TC-08 | API 根路径可达 | 应用 Ready | `curl http://<svc>/` | 返回 service/version/status | 待实测 | FR-10 / verify.sh |
| TC-09 | Prometheus 指标端点 | 应用 Ready | `curl http://<svc>/actuator/prometheus` | 指标文本含 task_created_total | 待实测 | FR-01 / verify.sh |
| TC-10 | Health 端点 | 应用 Ready | `curl http://<svc>/actuator/health` | {"status":"UP"} | 待实测 | FR-01 / verify.sh |
| TC-11 | CRUD 创建+查询 | 应用 Ready | `curl -X POST .../api/tasks -d '{"title":"test-task"}'` | 201 + title 回显，列表可见 | 待实测 | FR-01 / verify.sh |
| TC-12 | PVC 已绑定(Bound) | deploy.sh 完成 | `kubectl get pvc task-db-data -n task-service` | STATUS=Bound，1Gi | 待实测 | FR-01 / verify.sh 新增 |
| TC-13 | h2-server 数据库运行 | deploy.sh 完成 | `kubectl get pod -l app=h2-server -n task-service` | Running + Ready | 待实测 | FR-01 / verify.sh 新增 |
| TC-14 | securityContext 生效 | deploy.sh 完成 | `kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.securityContext}'` | runAsNonRoot=true, runAsUser=1000 | 待实测 | FR-05 / verify.sh 新增 |
| TC-15 | Secret 被 Deployment 引用 | create-secret.sh 已运行 | `kubectl get deploy task-service -o yaml \| grep -A2 secretRef` | envFrom 含 task-service-secrets | 待实测 | FR-04 / verify.sh 新增 |
| TC-16 | HPA 指标就绪 | metrics-server 就绪 | `kubectl get hpa task-service-hpa -n task-service` | TARGETS 非 unknown（如 5%/70%） | 待实测 | FR-12 / verify.sh 新增 |
| TC-17 | 版本端点可辨识 | 应用 Ready（build-info） | `curl http://<svc>/actuator/info` | 返回 {"build":{"version":"1.0.0"}} | 待实测 | FR-10 / verify.sh 新增 |
| TC-18 | 持久化正向验证 | 全量部署完成 | `bash verify.sh`（持久化段） | Pod 删除重建后标记数据仍存在，PASS | 待实测 | FR-01/02 / verify.sh |
| TC-19 | 持久化反向验证 | 人为回退 DB_URL 为 mem 模式后 apply | `bash verify.sh`（持久化段） | 该段必须 FAIL（验证脚本有效性） | 待实测 | FR-02 / verify.sh |
| TC-20 | Pod 删除自动重建 | 全量部署完成 | `bash fault-test.sh`（场景1） | Pod 重建，Service 全程可用 | 待实测 | FR-01 / fault-test.sh |
| TC-21 | OOMKill 自愈 | 全量部署完成 | `bash fault-test.sh`（场景2） | OOMKilled + restartCount 增长 | 待实测 | FR-01 / fault-test.sh |
| TC-22 | 滚动更新版本可辨识 | 全量部署完成 | `bash fault-test.sh`（场景3） | 输出"更新前 1.0.0 → 更新后 1.1.0" | 待实测 | FR-10 / fault-test.sh |
| TC-23 | 回滚版本恢复 | 场景3 完成 | `bash fault-test.sh`（场景4） | 回滚后版本恢复 1.0.0（闭环） | 待实测 | FR-10 / fault-test.sh |
| TC-24 | HPA 压测扩容 | 全量部署完成 | `bash hpa-test.sh` | 副本 2 → ≥3（CPU>70% 触发） | 待实测 | FR-09 / hpa-test.sh |
| TC-25 | HPA 负载回落缩容 | TC-24 完成 | hpa-test.sh 回缩段 | 300s 稳定窗后回缩至 2 | 待实测 | FR-09/12 / hpa-test.sh |
| TC-26 | 单元测试全绿 | JDK 17 + Maven | `cd src && mvn test` | 15/15 通过，BUILD SUCCESS | ✅ 已实测通过（2026-12-23 本地 JBR 21） | FR-06 / mvn test |
| TC-27 | 删 PVC 反向验证 | 专用测试环境 | `kubectl delete pvc task-db-data` 后 `bash verify.sh` | PVC 检查项 FAIL（验证后重新部署恢复） | 待实测 | FR-11 / verify.sh |

## 补充说明

- TC-19/TC-27 为反向验证用例：人为制造故障证明检查项有效（非摆设），执行后须恢复部署；
- TC-26 已在本地验证通过（IDEA 捆绑 Maven + JBR Java 21 运行，Spring Boot 3.2 官方支持 Java 21）；
- 全部用例在全新 VM 按 `setup.sh → create-secret.sh → deploy.sh → verify.sh → fault-test.sh → hpa-test.sh` 顺序执行（对应 TC-43 全局回归）。