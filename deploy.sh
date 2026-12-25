#!/bin/bash
# ============================================================
# 一键部署脚本
# 前提：已执行 setup.sh 完成环境搭建，且已运行 scripts/create-secret.sh
# 用法：bash deploy.sh [--db h2|mysql]
#   --db h2     默认模式：h2-server（TCP Server + PVC 持久化）
#   --db mysql  选做模式：MySQL 8 低配单副本（内存水位 >85% 时拒绝）
# 部署顺序：镜像构建 → Namespace → ConfigMap → 存储层 → 应用 → 监控栈 → HPA
# 关键约束：数据库必须先于应用就绪，否则应用 DataSource
#           初始化失败导致 CrashLoopBackOff
# ============================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

# 参数解析
DB_MODE="h2"
while [[ $# -gt 0 ]]; do
    case $1 in
        --db) [[ ${2:-} == h2 || ${2:-} == mysql ]] || { echo 'Usage: bash deploy.sh --db h2|mysql'; exit 2; }; DB_MODE=$2; shift 2;;
        *) echo "未知参数: $1（用法: bash deploy.sh [--db h2|mysql]）"; exit 1;;
    esac
done

echo "=========================================="
echo " SpringBoot 应用 K8s 部署（数据库模式: $DB_MODE）"
echo "=========================================="

# 1. 构建应用镜像
echo "[1/8] 构建 task-service 镜像（多阶段）..."
cd src
# 如果使用 minikube docker-env 则镜像直接在 minikube 内
if command -v minikube &>/dev/null; then
    docker_env=$(minikube docker-env)
    eval "$docker_env"
    echo "  -> 使用 minikube 内置 Docker"
    # 禁用 buildx container builder（避免拉取 moby/buildkit 镜像失败），走经典构建
    export DOCKER_BUILDKIT=0
fi
docker build -t task-service:1.0.0 .
cd "$SCRIPT_DIR"

# 2. 构建数据库镜像
echo "[2/8] 构建 h2-server 数据库镜像..."
docker build -t h2-server:1.0.0 docker/h2-server/
docker images | grep -E "task-service|h2-server" || true
echo "OK - 镜像构建完成"

# 3. 创建 Namespace
echo "[3/8] 创建 Namespace..."
kubectl apply -f k8s/app/00-namespace.yaml

# 4. 部署配置
echo "[4/8] 部署 ConfigMap..."
echo "ConfigMap will be applied after database readiness"

# 4.5 凭据检测：Secret 不存在时自动生成（环境变量已设）或提示中止
if ! kubectl get secret task-service-secrets -n task-service &>/dev/null; then
    if [ -n "$DB_USERNAME" ] && [ -n "$DB_PASSWORD" ] && [ -n "$GRAFANA_ADMIN_PASSWORD" ]; then
        echo "  -> 检测到凭据环境变量，自动生成 Secret..."
        bash scripts/create-secret.sh --non-interactive
    else
        echo "  ERROR: Secret 'task-service-secrets' 不存在。"
        echo "    方式一：bash scripts/create-secret.sh   （交互式输入，推荐）"
        echo "    方式二：设置环境变量 DB_USERNAME / DB_PASSWORD / GRAFANA_ADMIN_PASSWORD 后重跑"
        exit 1
    fi
fi

# 5. 部署存储层（必须先于应用就绪）
if [ "$DB_MODE" = "mysql" ]; then
    echo "[5/8] 部署 MySQL（--db mysql 选做模式）..."
    # 内存预检：MySQL 模式总内存逼近 4G 上限，水位过高时拒绝并提示回退
    MEM_USAGE=$(kubectl top nodes 2>/dev/null | awk 'NR==2 {gsub(/%/,""); print $5}' || true)
    if [ -n "$MEM_USAGE" ] && [ "$MEM_USAGE" -gt 85 ] 2>/dev/null; then
        echo "  ERROR: 节点内存水位 ${MEM_USAGE}% > 85%，MySQL 模式可能压垮 2核4G 环境"
        echo "  请回退默认模式: bash deploy.sh --db h2"
        exit 1
    fi
    mysql_user=task_app
    admin=$(kubectl get secret mysql-admin -n task-service --ignore-not-found -o name)
    volume=$(kubectl get pvc mysql-data -n task-service --ignore-not-found -o name)
    if [[ -z "$admin" && -n "$volume" ]]; then
        # Legacy PVC was initialized with DB_PASSWORD as the root password.
        echo "Legacy MySQL PVC: retaining original root credentials"
        mysql_user=root
        sed -e 's/name: mysql-admin/name: task-service-secrets/' -e 's/key: password/key: DB_PASSWORD/' \
            -e 's/-u task_app/-u root/' k8s/app/06-mysql.yaml | kubectl apply -f -
    else
        if [[ -z "$admin" ]]; then
            openssl rand -hex 24 | tr -d '\n' | kubectl create secret generic mysql-admin -n task-service --from-file=password=/dev/stdin
        fi
        kubectl apply -f k8s/app/06-mysql.yaml
    fi
    if ! kubectl rollout status deployment/mysql -n task-service --timeout=180s; then
        echo "  ERROR: MySQL 180 秒内未就绪（首次初始化较慢），排查："
        echo "    kubectl logs deployment/mysql -n task-service"
        exit 1
    fi
    # 覆盖 ConfigMap 为 MySQL 连接（--dry-run 管道幂等）
    kubectl create configmap task-service-config -n task-service \
        --from-literal=SPRING_PROFILES_ACTIVE=prod \
        --from-literal=LOG_LEVEL=INFO \
        --from-literal=SPRING_DATASOURCE_USERNAME="$mysql_user" \
        --from-literal=DB_DRIVER=com.mysql.cj.jdbc.Driver \
        --from-literal="DB_URL=jdbc:mysql://mysql:3306/tasks?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC" \
        --dry-run=client -o yaml | kubectl apply -f -
    echo "OK - MySQL 就绪（切换不会迁移数据）"
else
    echo "[5/8] 部署存储层（PVC + h2-server）..."
    h2_id=$(docker image inspect --format '{{.Id}}' h2-server:1.0.0)
    h2_tag="h2-server:build-${h2_id:7:16}"
    docker tag h2-server:1.0.0 "$h2_tag"
    sed "s|image: h2-server:1.0.0|image: $h2_tag|" k8s/app/05-h2-db.yaml | kubectl apply -f -
    # 轮询等待 PVC 绑定（kubectl wait --for=bound 对 PVC 无效：Bound 是
    # status.phase 而非 condition，该语法永远超时；改用 jsonpath 轮询）
    PVC_OK=false
    for i in $(seq 1 24); do
        if [ "$(kubectl get pvc task-db-data -n task-service -o jsonpath='{.status.phase}' 2>/dev/null)" = "Bound" ]; then
            PVC_OK=true
            break
        fi
        sleep 5
    done
    if [ "$PVC_OK" = false ]; then
        echo "  ERROR: PVC 120 秒内未绑定，排查步骤："
        echo "    kubectl get storageclass                                # 确认默认 standard 存在"
        echo "    kubectl describe pvc task-db-data -n task-service       # 查看 events 报错"
        echo "    minikube addons list                                    # 检查存储插件状态"
        exit 1
    fi
    kubectl rollout status deployment/h2-server -n task-service --timeout=120s
    kubectl apply -f k8s/app/01-configmap.yaml
    echo "OK - h2-server 数据库就绪"
fi

# 6. 部署应用
echo "[6/8] 部署 task-service（2 副本）..."
app_id=$(docker image inspect --format '{{.Id}}' task-service:1.0.0)
app_tag="task-service:build-${app_id:7:16}"
docker tag task-service:1.0.0 "$app_tag"
# Include environment source revisions in the Pod template.
revision=$(kubectl get cm/task-service-config secret/task-service-secrets -n task-service -o jsonpath='{range .items[*]}{.metadata.resourceVersion}{"-"}{end}')
[[ "$revision" =~ ^[0-9]+-[0-9]+-$ ]] || exit 1
sed -e "s|image: task-service:1.0.0|image: $app_tag|" \
    -e "/^      annotations:/a\        deployment-config: \"$DB_MODE-$revision\"" \
    k8s/app/03-deployment.yaml | kubectl apply -f -
echo "Deploying $app_tag ($DB_MODE)"

# 7. 部署监控栈
echo "[7/8] 部署 Prometheus + Grafana + 指标采集..."
bash scripts/kubelet-ca.sh
kubectl apply -f k8s/monitoring/prometheus.yaml
kubectl apply -f k8s/monitoring/kube-state-metrics.yaml
kubectl apply -f k8s/monitoring/node-exporter.yaml
bash load-dashboard.sh
kubectl apply -f k8s/monitoring/grafana.yaml

# 8. 部署 HPA（等待 metrics-server 收集到数据后再应用）
echo "[8/8] 部署 HPA..."
sleep 10
kubectl apply -f k8s/app/04-hpa.yaml || echo "  WARNING: HPA 可能需要等 metrics-server 就绪后重试"

# 等待 Pod Ready
echo ""
echo "等待 Pod 就绪..."
for component in task-service prometheus grafana; do
    kubectl rollout status deployment/"$component" -n task-service --timeout=180s
done
echo ""
echo "=========================================="
echo " 部署状态"
echo "=========================================="
kubectl get pods -n task-service -o wide
echo ""
kubectl get svc -n task-service
echo ""
kubectl get pvc -n task-service
echo ""
echo "=========================================="
echo " 访问方式"
echo "=========================================="
NODE_IP=$(minikube ip 2>/dev/null || echo "<minikube-ip>")
echo "应用 API:  minikube service task-service -n task-service --url"
echo "Grafana:   http://${NODE_IP}:30300"
echo "Prometheus: kubectl port-forward svc/prometheus 9090:9090 -n task-service"
echo ""
echo "下一步：bash verify.sh 验证部署结果"
echo "=========================================="
