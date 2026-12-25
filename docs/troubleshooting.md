# 部署问题与处理记录

## 本轮 H2 环境复测

| 现象 | 定位与原因 | 处置 | 复测与预防 |
|---|---|---|---|
| cAdvisor 报 x509 | RBAC 允许读取，但证书仅有 DNS:minikube，默认 CA 校验返回 19 | 用 scripts/kubelet-ca.sh 校验并导入节点公开证书链，采集时指定 minikube | 目标恢复 UP。证书轮换后重新加载，保留 TLS 校验。证据 [10a](../assets/screenshot/10a-采集证书报错.png) [10b](../assets/screenshot/10b-证书链验证.png) |
| 目标 UP，面板无数据 | 原始 Pod 汇总样本的 container 为空，旧查询将它排除 | 限定 job、namespace 与 pod，使用空标签汇总 | CPU 和内存各两条。更换运行时先查标签。证据 [11a](../assets/screenshot/11a-指标标签排查.png) [11b](../assets/screenshot/11b-指标采集通过.png) |
| 创建任务 HTTP 415 | 原始请求未声明 JSON，空响应触发解析错误 | 显式设置 Content-Type，成功回读后才允许重建 | 任务 2881 可读。证据 [12a](../assets/screenshot/12a-任务创建失败.png) [09](../assets/screenshot/09-H2数据库重建.png) |
| curl 无法解析 URL | ClusterIP 的 minikube service 输出不能直接作为 URL | 使用本机 18088 端口转发 | H2 重建通过，退出时回收转发进程 |
| 17 项通过、4 项失败 | 手动请求返回 200 和 201，原端口占用或时序未单独证实 | 使用 127.0.0.1:18089，等待 5 秒 | 21 项通过。复发时记录转发日志与响应码。证据 [02](../assets/screenshot/02-verify全项PASS.png) |

## 早期版本排错存档

以下保留当时的配置和诊断过程。当前 HPA 使用 CPU 单指标，实际操作以[首页](../readme.md)为准。


> 每条记录按「现象 → 定位过程 → 根因 → 修复方案 → 验证结果」五要素整理，可按文档重演定位过程。

## 排错记录 1：Grafana Service nodePorts 非法字段导致 30300 端口不可达

**现象**：部署监控栈后浏览器访问 `http://<minikube-ip>:30300` 无法打开 Grafana 登录页；verify.sh 的"Grafana HTTP 响应"检查项 FAIL。

**定位过程**：
```bash
kubectl get svc grafana -n task-service
# PORT(S) 列显示 3000:3XXXX/TCP（NodePort 随机分配，非 30300）
kubectl apply -f k8s/monitoring/grafana.yaml
# 输出告警：unknown field "spec.nodePorts"（K8s 1.27+ 服务端严格校验）
```

**根因**：Service 清单使用了不存在的顶层字段 `nodePorts:`。K8s API 中 NodePort 端口号应写入 `spec.ports[].nodePort`，而非自定义的 `spec.nodePorts` 列表。K8s 1.27+ 默认开启服务端字段严格校验，该字段被拒绝后 NodePort 由集群随机分配，30300 固定端口失效。

**修复方案**：删除非法的 `nodePorts:` 段，改用标准写法：
```yaml
ports:
  - port: 3000
    targetPort: 3000
    protocol: TCP
    name: http
    nodePort: 30300   # NodePort 写在 ports[] 内
type: NodePort
```

**验证结果**：重新 apply 后 `kubectl get svc grafana` 显示 `3000:30300/TCP`，浏览器访问 30300 返回 Grafana 登录页，verify.sh 对应检查项 PASS。

---

## 排错记录 2：H2 内存模式导致"持久化验证"失真（验证不实）

**现象**：原 verify.sh 的持久化验证段声称验证通过，但实际数据在 Pod 重建后已丢失——验证只检查了 `/actuator/health` 返回 UP，未检查数据本身。

**定位过程**：
```bash
# 1. 创建任务
curl -X POST .../api/tasks -d '{"title":"t1"}'
# 2. 删除 Pod 重建后查询
curl .../api/tasks
# 返回空列表——数据丢失！但 health 检查是 UP
# 3. 查看配置
kubectl get configmap task-service-config -n task-service -o yaml
# DB_URL: jdbc:h2:mem:tasks —— 内存数据库，Pod 销毁即丢数据
```

**根因**：H2 `mem:`（内存）模式下数据存于 JVM 堆内，Pod 删除即丢失。且原方案存在更深层的架构问题：即使改为 H2 文件模式，嵌入式文件锁在多副本（2 副本 + 滚动更新 maxSurge=1 + HPA 扩容）场景下跨 Pod 失效，会导致锁冲突与数据损坏。

**修复方案**：引入独立 h2-server 组件（TCP Server 模式 + PVC 持久化）：
- 新增 `docker/h2-server/Dockerfile` 与 `k8s/app/05-h2-db.yaml`（PVC task-db-data 1Gi + 单副本 Deployment + Service 9092）
- DB_URL 切换为 `jdbc:h2:tcp://h2-server:9092/tasks;DB_CLOSE_DELAY=-1`
- verify.sh 持久化段重写：创建唯一时间戳标记任务 → 删 Pod 重建 → 断言标记数据仍存在

**验证结果**：正向——Pod 删除重建后标记数据仍存在，检查 PASS；反向——人为回退 DB_URL 为 `mem:` 模式后重跑，该段 FAIL（证明检查真实有效，见 test-cases.md TC-19）。

---

## 排错记录 3：国内网络环境镜像/依赖拉取失败

**现象**：`docker build` 拉取 `maven:3.9-eclipse-temurin-17` 等基础镜像超时；`mvn` 下载依赖缓慢甚至失败。

**定位过程**：
```bash
docker pull maven:3.9-eclipse-temurin-17
# timeout / connection reset —— 直连 Docker Hub 不稳定
mvn dependency:resolve
# Downloading... 长时间无进展 —— 直连 Maven Central 缓慢
```

**根因**：国内网络访问境外镜像源（Docker Hub / Maven Central）不稳定。

**修复方案**：
- Docker：setup.sh 中配置国内镜像加速器（阿里云等 registry-mirrors）
- Maven：`~/.m2/settings.xml` 配置阿里云镜像（`https://maven.aliyun.com/repository/public` mirrorOf central）
- h2-server 镜像构建：Dockerfile 内直接从阿里云 Maven 镜像 wget h2 jar，避免构建期依赖境外源
- K8s 组件镜像：kube-state-metrics / node-exporter 等优先配置国内可达源

**验证结果**：镜像构建与依赖下载恢复正常速度，全新 VM 30 分钟内可完成环境搭建到全量部署（NFR-02）。

---

## 排错记录 4：metrics-server 未就绪导致 HPA TARGETS 显示 unknown

**现象**：`kubectl get hpa` 的 TARGETS 列显示 `<unknown>/70%`，压测后 HPA 不扩容。

**定位过程**：
```bash
kubectl get hpa task-service-hpa -n task-service
# TARGETS: <unknown>/70%, <unknown>/80%
kubectl top pods -n task-service
# error: Metrics API not ready —— metrics-server 未就绪
kubectl get pods -n kube-system | grep metrics
# metrics-server 未运行或刚启动未完成数据收集
```

**根因**：HPA 依赖 metrics-server 提供的 Metrics API（`metrics.k8s.io`）计算 CPU/内存利用率。metrics-server 未就绪（未启用插件 / 刚启动未完成首轮采集，通常需 1~2 分钟）时 HPA 无法取数，TARGETS 显示 unknown 且不会触发扩缩。

**修复方案**：
- setup.sh 中启用 minikube metrics-server 插件（`minikube addons enable metrics-server`）
- deploy.sh 部署 HPA 前等待 10 秒；hpa-test.sh 压测前预检 `kubectl top nodes`，并在扩容失败时输出排查指引（top 无数据 → metrics-server 未就绪）

**验证结果**：metrics-server 就绪后 `kubectl top pods` 正常输出，HPA TARGETS 显示实际利用率（如 `5%/70%`），压测触发扩容成功。

---

## 排错记录 5：HPA 内存辅助指标在 JVM 场景永久阻止缩容（VM 实测发现）

**现象**：hpa-test.sh 压测扩容成功（2→3 副本，CPU 84%>70% 触发），但停止压测后等待 360 秒 + 90 秒，副本数始终为 3 不回缩。`kubectl get hpa` 显示 `TARGETS: 2%/70%, 73%/80%`——CPU 已回落到 2%，内存 73%。

**定位过程**：
```bash
kubectl get hpa task-service-hpa -n task-service
# TARGETS: 2%/70%, 73%/80%  REPLICAS: 3
# CPU 远低于阈值，但副本不缩——怀疑内存指标阻止
```

**根因**：HPA 缩容建议公式为 `desiredReplicas = ceil(currentReplicas × currentUtil / targetUtil)`。按内存指标计算：`ceil(3 × 73% / 80%) = ceil(2.74) = 3`——HPA 判定缩到 2 副本会使内存升至约 109%（超 80% 阈值），故保持 3。**深层原因**：该公式假设总负载不变、均摊到更少副本后每副本利用率等比上升；但 JVM 堆内存是常驻内存，不随副本数均摊——每个 Pod 的堆占用独立且基本恒定，HPA 的均摊假设对 JVM 常驻内存失效，导致内存指标在扩容后永久阻止缩容。

**修复方案**：HPA 改回 CPU 单指标（删除 memory 辅助指标），保留 scaleDown 300s 稳定窗防抖。JVM 场景的内存保护已由 Pod resources.limits（512Mi）+ OOMKill 兜底，无需 HPA 内存指标参与。

**验证结果**：删除内存指标后，CPU 2% << 70%，HPA 在 300s 缩容稳定窗后自动回缩至 2 副本，扩缩闭环完整。

---

## 附：设计取舍说明

| 决策 | 原因 |
|------|------|
| H2 TCP Server 而非嵌入式文件模式 | 多副本/滚动更新场景嵌入式文件锁跨 Pod 失效（详见排错记录 2） |
| H2 而非 MySQL 作为默认库 | 2核4G 内存预算：MySQL + HPA 满配约 82% 贴线；H2 server 仅 +128Mi。MySQL 保留为 `--db mysql` 选做模式 |
| readOnlyRootFilesystem 未启用 | JVM/Tomcat/H2 需写临时目录与工作目录，启用需额外 emptyDir 挂载改造，风险收益比不划算（已通过非 root + 禁提权 + drop ALL 达到最小权限目标） |
| Dockerfile 保留 -DskipTests | 测试前移至本地 `mvn test` 与 CI `mvn -B verify` 执行，镜像构建仅打包（加速构建，测试覆盖不缺失） |
