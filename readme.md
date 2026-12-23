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
│   └── screenshot/             # 部署过程截图（命名规范见目录内 README）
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
