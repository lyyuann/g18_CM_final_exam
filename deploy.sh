#!/bin/bash
# ============================================================
# 一键部署脚本
# 前提：已执行 setup.sh 完成环境搭建
# 用法：bash deploy.sh
# ============================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

echo "=========================================="
echo " SpringBoot 应用 K8s 部署"
echo "=========================================="

# 1. 构建镜像
echo "[1/6] 构建 Docker 镜像（多阶段）..."
cd src
# 如果使用 minikube docker-env 则镜像直接在 minikube 内
if command -v minikube &>/dev/null; then
    eval $(minikube docker-env)
    echo "  -> 使用 minikube 内置 Docker"
fi
docker build -t task-service:1.0.0 .
docker images task-service
cd "$SCRIPT_DIR"
echo "OK - 镜像构建完成"

# 2. 创建 Namespace
echo "[2/6] 创建 Namespace..."
kubectl apply -f k8s/app/00-namespace.yaml

# 3. 部署配置
echo "[3/6] 部署 ConfigMap..."
kubectl apply -f k8s/app/01-configmap.yaml

# 4. 部署应用
echo "[4/6] 部署 task-service（2 副本）..."
kubectl apply -f k8s/app/03-deployment.yaml

# 5. 部署监控栈
echo "[5/6] 部署 Prometheus + Grafana + 指标采集..."
kubectl apply -f k8s/monitoring/prometheus.yaml
kubectl apply -f k8s/monitoring/kube-state-metrics.yaml
kubectl apply -f k8s/monitoring/node-exporter.yaml
bash load-dashboard.sh
kubectl apply -f k8s/monitoring/grafana.yaml

# 6. 部署 HPA（等待 metrics-server 收集到数据后再应用）
echo "[6/6] 部署 HPA..."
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
echo "=========================================="
echo " 访问方式"
echo "=========================================="
NODE_IP=$(minikube ip 2>/dev/null || echo "<minikube-ip>")
echo "应用 API:  minikube service task-service -n task-service --url"
echo "Grafana:   http://${NODE_IP}:30300 (admin/admin123)"
echo "Prometheus: kubectl port-forward svc/prometheus 9090:9090 -n task-service"
echo ""
echo "下一步：bash verify.sh 验证部署结果"
echo "=========================================="
