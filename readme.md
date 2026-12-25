# G18 - SpringBoot 后端容器化与运行监控

## 项目简介

基于 Docker 多阶段构建、Kubernetes 编排调度、Prometheus + Grafana 可观测体系的 SpringBoot 微服务容器化部署与监控实战。

**覆盖能力链路：容器化 → 编排调度 → 观测运维 → 持续交付（滚动更新/回滚）**

## 技术栈

| 层次 | 组件 | 版本 |
|------|------|------|
| 应用 | Spring Boot | 3.2.0 |
| 构建 | Docker (multi-stage) | 24.x |
| 编排 | minikube (K8s) | v1.28+ |
| 监控 | Prometheus | v2.48.0 |
| 可视化 | Grafana | v10.2.3 |
| 指标 | micrometer + prometheus registry | 内置 |
| 容器指标 | kube-state-metrics + node-exporter | v2.10 / v1.7 |

## 环境要求

- Ubuntu 22.04 虚拟机
- **2 核 4 GB** 以上
- 能访问 Docker Hub 或配置的国内镜像源

## 快速开始

### 1. 搭建环境

```bash
sudo bash setup.sh
```

自动完成：Docker → kubectl → minikube → metrics-server 插件。

### 2. 生成凭据（首次部署）

```bash
bash scripts/create-secret.sh
```

交互式设置数据库凭据与 Grafana 管理员密码（敏感值不入 Git 仓库）。
也可设置环境变量 `DB_USERNAME` / `DB_PASSWORD` / `GRAFANA_ADMIN_PASSWORD` 后由 deploy.sh 自动生成。

### 3. 部署应用 + 监控

```bash
bash deploy.sh
```

自动完成：构建镜像（应用 + h2-server 数据库）→ 部署存储层（PVC）→ 部署应用 → 部署监控栈 → 部署 HPA。

### 4. 加载 Grafana 仪表盘

```bash
bash load-dashboard.sh
```

### 5. 验证

```bash
bash verify.sh
```

### 6. 故障注入测试

```bash
bash fault-test.sh
```

### 单元测试

```bash
cd src && mvn test
```

覆盖 TaskController 全部 CRUD 接口（12 用例）与 Task 实体默认值逻辑（3 用例），共 15 个用例，使用 H2 内存库，不依赖外部环境。测试由本地 `mvn test` 与 GitHub Actions CI（`.github/workflows/ci.yml`）执行；镜像构建时保留 `-DskipTests` 以加速（测试已前移至构建前执行）。

## 访问入口

| 服务 | 地址 | 凭据 |
|------|------|------|
| Task API | `minikube service task-service -n task-service --url` | - |
| Prometheus | `kubectl port-forward svc/prometheus 9090:9090 -n task-service` → localhost:9090 | - |
| Grafana | `http://$(minikube ip):30300` | admin / 密码由 create-secret.sh 设置（仅本地演示环境） |

## 项目结构

```
├── .github/                    # GitHub 协作模板
│   ├── pull_request_template.md
│   └── ISSUE_TEMPLATE/         # feature / bug 模板
├── assets/
│   └── screenshot/             # 部署过程截图
├── docker/
│   └── h2-server/
│       └── Dockerfile          # H2 数据库镜像（TCP Server 模式）
├── docs/
│   ├── git-workflow.md         # Git 协作工作流规范
│   ├── test-cases.md           # 验证用例表（27 条，含反向验证）
│   └── troubleshooting.md      # 排错记录（4 条）+ 设计取舍说明
├── k8s/
│   ├── app/                    # 应用编排
│   │   ├── 00-namespace.yaml
│   │   ├── 01-configmap.yaml
│   │   ├── 02-secret.example.yaml   # Secret 键契约模板（真实值由脚本生成）
│   │   ├── 03-deployment.yaml
│   │   ├── 04-hpa.yaml
│   │   └── 05-h2-db.yaml       # PVC + h2-server 数据库
│   └── monitoring/             # 监控栈
│       ├── prometheus.yaml
│       ├── grafana.yaml
│       ├── kube-state-metrics.yaml
│       └── node-exporter.yaml
├── scripts/
│   └── create-secret.sh        # 凭据生成（敏感值不入 Git）
├── src/                        # SpringBoot 应用
│   ├── Dockerfile              # 多阶段构建（非 root，UID 1000）
│   ├── pom.xml
│   ├── src/main/...            # 应用代码
│   └── src/test/...            # 单元测试（15 用例）
├── setup.sh                    # 环境一键搭建
├── deploy.sh                   # 部署一键执行
├── verify.sh                   # 验证脚本
├── fault-test.sh               # 故障注入测试
├── load-dashboard.sh           # Grafana 面板加载
├── grafana-dashboard.json      # 自定义监控面板
├── report/                     # 实验报告
├── slides/                     # 答辩 PPT
└── readme.md
```

## 分工

| 成员 | 职责 |
|------|------|
| 成员A（组长） | 环境与构建：Dockerfile + K8s 编排 + 滚动更新配置 |
| 成员B | 验证与运维：Prometheus/Grafana + 故障注入 + HPA 测试 |

## 设计文档

详见 `report/期末综合实践作业报告.docx`

---

*第18组 | 数据科学与大数据技术 | 云计算技术期末综合实践*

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
