# 部署过程截图

本目录存放部署、验证、故障注入、HPA 压测等过程的终端截图与 Grafana 面板截图。

## 命名规范

`步骤编号-描述.png`

## 建议截图清单

| 文件名 | 内容 |
|--------|------|
| `01-环境搭建完成-minikube状态.png` | setup.sh 执行完成，minikube status |
| `02-凭据生成-secret创建成功.png` | create-secret.sh 输出 |
| `03-部署完成-pod列表.png` | deploy.sh 完成，kubectl get pods 全部 Running |
| `04-PVC绑定状态.png` | kubectl get pvc 显示 Bound |
| `05-verify全项PASS.png` | verify.sh 输出（含持久化验证段） |
| `06-fault-test四场景通过.png` | fault-test.sh 场景 1~4 输出 |
| `07-滚动更新版本对比.png` | 场景 3 输出"更新前 1.0.0 → 更新后 1.1.0" |
| `08-hpa扩容证据链.png` | hpa-test.sh 输出"扩容前 2 → 扩容中 N → 回缩 2" |
| `09-grafana面板.png` | Grafana 仪表盘（CPU/内存/QPS 曲线） |
| `10-securityContext生效.png` | jsonpath 检查输出 |