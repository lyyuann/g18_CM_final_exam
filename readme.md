# 基于 Kubernetes 的 Spring Boot 容器化部署与监控

第 18 组 · 任务管理服务。两个 Spring Boot 副本共用 H2 Server，Prometheus 分别采集应用与节点指标，Grafana 展示请求、资源占用和副本变化。

[实验报告](report/期末综合实践作业报告.docx) · [测试用例](docs/test-cases.md) · [故障排查](docs/troubleshooting.md) · [实验截图](assets/screenshot/截图索引.md) · [分工与合并记录](docs/git-workflow.md) · [答辩 PPT](slides/答辩.pptx)

## 实测结果

| 检查 | Ubuntu 虚拟机结果 |
|---|---|
| [部署检查](assets/screenshot/02-verify全项PASS.png) | 21 项通过，0 项失败 |
| [集群状态](assets/screenshot/13-K8s部署状态.png) | 7 个 Pod 就绪，两个 PVC 已绑定。HPA 按 CPU 70% 调节 2–5 个副本 |
| [数据库重建](assets/screenshot/09-H2数据库重建.png) | H2 Pod UID 改变，原卷未换，任务 2881 可读 |
| [采集目标](assets/screenshot/14-Prometheus采集状态.png) | API Server、节点、cAdvisor 和 Pod 共 7/7 UP |

![两个应用副本的 CPU、内存和就绪状态](assets/screenshot/07-grafana面板.png)

## 部署结构

```mermaid
flowchart LR
  S[task-service 80] --> A[Spring Boot A 8080]
  S --> B[Spring Boot B 8080]
  A --> H[H2 Server 9092]
  B --> H
  H --> V[(task-db-data)]
  G[Grafana 30300] --> P[Prometheus 9090]
  P --> A
  P --> B
  P --> K[kubelet / cAdvisor]
  P --> E[node-exporter / kube-state-metrics]
  M[metrics-server] --> X[HPA]
  X --> D[应用 Deployment]
```

虚拟机实测基于 611064d 和现场修复，修复通过 PR #11 归档。双副本共享单节点和单实例数据库，实验验证了副本替换和数据恢复。

## 复现 H2 环境

实测使用 VMware、Ubuntu 24.04、Docker CLI 29.1.3、Minikube 1.39.0 和 Kubernetes / kubectl 1.28.15。使用普通用户运行 Docker 驱动。建议给节点分配 2 核、4 GiB，并为 Ubuntu 另留资源。需要 Bash、curl、Python 3、OpenSSL 和可访问的镜像及 Maven 依赖源。环境安装参考 [setup.sh](setup.sh)，已有环境无需重装。

在仓库根目录执行。首次创建集群使用下列 start 命令，已有默认集群执行 minikube start 即可。

```bash
minikube start --driver=docker --cpus=2 --memory=4096 --kubernetes-version=v1.28.15
minikube addons enable metrics-server
minikube addons enable default-storageclass
minikube addons enable storage-provisioner
kubectl config current-context
kubectl get nodes
```

确认当前上下文为 minikube、节点 Ready。首次部署运行 `bash scripts/create-secret.sh` 交互设置凭据。已有环境复用原 Secret，不要覆盖数据库密码。

```bash
bash deploy.sh --db h2
kubectl get pods,svc,pvc,hpa -n task-service
```

应用与数据库镜像在节点内构建，不要求推送外部仓库。源码见 [src](src/)，编排见 [k8s](k8s/)。部署后等待约一分钟再检查指标。

## 访问与验证

应用和 Prometheus 均为 ClusterIP。下列两个转发命令分别在单独终端运行，保持窗口打开。

```bash
kubectl port-forward -n task-service svc/task-service 18089:80
kubectl port-forward -n task-service svc/prometheus 9090:9090
```

- 应用健康检查 http://127.0.0.1:18089/actuator/health ，任务列表 http://127.0.0.1:18089/api/tasks
- 采集状态 http://127.0.0.1:9090/targets 。Grafana 地址用 `echo "http://$(minikube ip):30300"` 查看，使用部署时设置的管理员凭据。
- 验证前按 Ctrl+C 关闭手动转发。`bash verify.sh` 会创建测试任务并重建应用 Pod，可能短暂中断服务。仅在实验环境运行。

## 部署更新和实测


在 Ubuntu 单节点 Minikube Docker 环境使用 Bash、Python 3 和 OpenSSL。先确认 kubectl 当前指向实验集群。使用 deploy.sh 部署，脚本根据本地镜像 ID 打标签，并把配置和凭据版本写入 Pod 模板。直接 apply 原始清单不会执行这些步骤。

- 默认执行 `bash deploy.sh --db h2`。切换执行 `bash deploy.sh --db mysql`。切换前暂停写入，等待发布完成。两个库分别保存数据，不自动迁移。旧库不会自动停止。
- 新 MySQL 使用 task_app 和 DB_PASSWORD，独立管理 mysql-admin。已有 mysql-data 且没有 mysql-admin 时按原版 root 和 DB_PASSWORD 兼容，请保留原凭据。变更 Secret 不会修改已有数据库密码。单副本数据库使用 Recreate，升级会短暂中断。
- 部署约一分钟后运行 `bash scripts/check-runtime.sh metrics`。检查两种应用容器指标。若无数据，在 Prometheus Targets 检查 kubernetes-cadvisor、kubelet 证书及 nodes/metrics 读取权限。Prometheus 用 emptyDir，升级时旧监控历史会清空。
- 仅在实验环境运行 `bash scripts/check-runtime.sh restart-db --confirm`。这会保留一条测试任务并重启当前数据库，期间服务短暂不可用。脚本核对 Pod UID 改变、PVC UID 和 PV 名不变、原任务 ID 和标题可读。需有 services/proxy 访问权限。

### Minikube 监控与验证

使用默认单节点 minikube。deploy.sh 在应用 Prometheus 清单前调用 scripts/kubelet-ca.sh，通过 minikube ssh 读取节点公开证书链，检查签名和 DNS 名 minikube，通过后创建 kubelet-ca。请勿提交本机证书和密钥。单独更新监控时先执行 bash scripts/kubelet-ca.sh，再应用 Prometheus 清单。证书轮换后重新加载配置，必要时重启 Prometheus，临时历史会清空。

本实验环境的 cAdvisor 使用空 container 标签表示 Pod 汇总。CPU 百分比以单核为基准。持久化验证通过本机 18088 端口提交 JSON，verify.sh 使用 18089 和 18081–18083。请确保这些端口空闲。

[查看实验截图索引](assets/screenshot/截图索引.md)
