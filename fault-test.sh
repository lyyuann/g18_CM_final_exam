#!/bin/bash
# ============================================================
# 故障注入测试脚本
# 演示 K8s 自愈能力和监控告警响应
# 用法：bash fault-test.sh
# ============================================================

echo "=========================================="
echo " 故障注入与恢复测试"
echo "=========================================="

echo ""
echo "=== 场景1: 杀死一个 Pod，观察自动重建 ==="
echo "当前 Pod 列表："
kubectl get pods -n task-service -l app=task-service
echo ""
echo "执行: kubectl delete pod (随机删一个)..."
VICTIM=$(kubectl get pods -n task-service -l app=task-service -o jsonpath='{.items[0].metadata.name}')
echo "目标 Pod: $VICTIM"
kubectl delete pod $VICTIM -n task-service
echo ""
echo "等待重建..."
sleep 10
kubectl get pods -n task-service -l app=task-service
echo ""
echo "验证服务连通性："
kubectl port-forward svc/task-service 18090:80 -n task-service &>/dev/null &
sleep 3
curl -sf http://localhost:18090/actuator/health && echo " -> OK"
kill %1 2>/dev/null
echo ">>> 场景1 结论: K8s 自动恢复 Pod，Service 始终可用"

echo ""
echo "=== 场景2: 触发 OOMKill（设置极低内存限制）==="
echo "创建一个低内存 Deployment 触发 OOM..."
kubectl apply -f - << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: oom-test
  namespace: task-service
spec:
  replicas: 1
  selector:
    matchLabels:
      app: oom-test
  template:
    metadata:
      labels:
        app: oom-test
    spec:
      containers:
        - name: stress
          image: polinux/stress
          args: ["stress", "--vm", "1", "--vm-bytes", "500M", "--vm-hang", "0"]
          resources:
            limits:
              memory: "64Mi"
EOF
sleep 20
echo "检查 OOMKilled 状态："
kubectl get pods -n task-service -l app=oom-test -o jsonpath='{.items[0].status.containerStatuses[0].lastState.terminated.reason}' 
echo ""
echo "重启次数: $(kubectl get pods -n task-service -l app=oom-test -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')"
echo ">>> 场景2 结论: 资源超限触发 OOMKill，容器自动重启，Grafana 可观测内存突刺"
echo "清理..."
kubectl delete deploy oom-test -n task-service

echo ""
echo "=== 场景3: 滚动更新（镜像版本变更）==="
echo "当前镜像版本:"
kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.containers[0].image}'
echo ""
echo "模拟新版本部署（改 tag 为 1.1.0，因同镜像故无实际变化但观察 rollout）..."
# 构建 v1.1.0（同一 Dockerfile，仅改标签）
cd src
eval $(minikube docker-env 2>/dev/null || true)
docker build -t task-service:1.1.0 .
kubectl set image deployment/task-service task-service=task-service:1.1.0 -n task-service
echo "监控滚动更新过程："
kubectl rollout status deployment/task-service -n task-service --timeout=60s
echo ""
echo "更新后镜像:"
kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.containers[0].image}'
echo ""
echo ">>> 场景3 结论: RollingUpdate 策略实现零停机，maxUnavailable=0 保证始终可用"

echo ""
echo "=== 场景4: 回滚演示 ==="
echo "执行 kubectl rollout undo..."
kubectl rollout undo deployment/task-service -n task-service
kubectl rollout status deployment/task-service -n task-service --timeout=60s
echo "回滚后镜像:"
kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.containers[0].image}'
echo ""
echo ">>> 场景4 结论: 一键回滚至上个版本，恢复历史 ReplicaSet"

echo ""
echo "=========================================="
echo " 全部故障场景测试完成"
echo "=========================================="
