#!/bin/bash
# ============================================================
# 一键部署脚本
# 前提：已执行 setup.sh 完成环境搭建
# 用法：bash deploy.sh
# 部署顺序：镜像构建 → Namespace → ConfigMap → 存储层(PVC+h2-server)
#           → 应用 → 监控栈 → HPA
# 关键约束：h2-server 必须先于应用就绪，否则应用 DataSource
#           初始化失败导致 CrashLoopBackOff
# ============================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

echo "=========================================="
echo " SpringBoot 应用 K8s 部署"
echo "=========================================="

# 1. 构建应用镜像
echo "[1/8] 构建 task-service 镜像（多阶段）..."
cd src
# 如果使用 minikube docker-env 则镜像直接在 minikube 内
if command -v minikube &>/dev/null; then
    eval $(minikube docker-env)
    echo "  -> 使用 minikube 内置 Docker"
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
kubectl apply -f k8s/app/01-configmap.yaml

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
echo "[5/8] 部署存储层（PVC + h2-server）..."
kubectl apply -f k8s/app/05-h2-db.yaml
if ! kubectl wait pvc task-db-data --for=bound --timeout=60s -n task-service 2>/dev/null; then
    echo "  ERROR: PVC 60 秒内未绑定，排查步骤："
    echo "    kubectl get storageclass                                # 确认默认 standard 存在"
    echo "    kubectl describe pvc task-db-data -n task-service       # 查看 events 报错"
    echo "    minikube addons list                                    # 检查存储插件状态"
    exit 1
fi
kubectl wait --for=condition=ready pod -l app=h2-server -n task-service --timeout=120s
echo "OK - h2-server 数据库就绪"

# 6. 部署应用
echo "[6/8] 部署 task-service（2 副本）..."
kubectl apply -f k8s/app/03-deployment.yaml

# 7. 部署监控栈
echo "[7/8] 部署 Prometheus + Grafana + 指标采集..."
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
kubectl wait --for=condition=ready pod -l app=task-service -n task-service --timeout=120s 2>/dev/null || true
kubectl wait --for=condition=ready pod -l app=prometheus -n task-service --timeout=120s 2>/dev/null || true
kubectl wait --for=condition=ready pod -l app=grafana -n task-service --timeout=120s 2>/dev/null || true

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
