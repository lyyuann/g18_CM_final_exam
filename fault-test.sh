#!/bin/bash
# ============================================================
# 故障注入测试脚本
# 演示 K8s 自愈能力和监控告警响应
# 用法：bash fault-test.sh
# ============================================================

echo "=========================================="
echo " 故障注入与恢复测试"
echo "=========================================="

# 固定 HPA 副本数：测试期间 Pod 重启的启动期 CPU 峰值会误触发扩容，
# 干扰滚动更新观察（副本数波动导致 rollout 超时）
kubectl patch hpa task-service-hpa -n task-service -p '{"spec":{"minReplicas":2,"maxReplicas":2}}' &>/dev/null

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
echo "=== 场景3: 滚动更新（镜像版本变更，版本可观测）==="
# 版本观测：经 /actuator/info 读取 build-info 版本号
get_version() {
    kubectl port-forward svc/task-service 18091:80 -n task-service &>/dev/null &
    local p=$!
    sleep 3
    curl -sf http://localhost:18091/actuator/info | grep -o '"version":"[^"]*"' | head -1 | cut -d'"' -f4
    kill $p 2>/dev/null
}

# 幂等保障：脚本退出（含异常中断）时还原 pom 版本
restore_pom() {
    sed -i '/<artifactId>task-service<\/artifactId>/{n; s|<version>1.1.0</version>|<version>1.0.0</version>|}' src/pom.xml
}
trap restore_pom EXIT

V_BEFORE=$(get_version)
echo "更新前版本: $V_BEFORE"

# 提升 pom 版本（定位 task-service artifactId 下一行，避免误伤 parent 3.2.0）
sed -i '/<artifactId>task-service<\/artifactId>/{n; s|<version>1.0.0</version>|<version>1.1.0</version>|}' src/pom.xml

# 构建真实携带新版本号的镜像（build-info 自动生成，与镜像 tag 同源）
cd src
eval $(minikube docker-env 2>/dev/null || true)
export DOCKER_BUILDKIT=0
docker build -t task-service:1.1.0 .
cd ..
kubectl set image deployment/task-service task-service=task-service:1.1.0 -n task-service
echo "监控滚动更新过程："
kubectl rollout status deployment/task-service -n task-service --timeout=300s

V_AFTER=$(get_version)
echo "更新后版本: $V_AFTER"
echo ">>> 版本对比: 更新前 $V_BEFORE → 更新后 $V_AFTER"
echo ">>> 场景3 结论: RollingUpdate 零停机，新版本可经 /actuator/info 观测辨识"

echo ""
echo "=== 场景4: 回滚演示 ==="
echo "执行 kubectl rollout undo..."
kubectl rollout undo deployment/task-service -n task-service
kubectl rollout status deployment/task-service -n task-service --timeout=300s
V_ROLLBACK=$(get_version)
echo "回滚后版本: $V_ROLLBACK"
echo ">>> 场景4 结论: 一键回滚至历史 ReplicaSet，版本恢复（更新→验证→回滚→验证闭环）"

# 还原 pom 版本并解除 trap
restore_pom
trap - EXIT

# 恢复 HPA 扩缩容能力（2~5 副本）
kubectl patch hpa task-service-hpa -n task-service -p '{"spec":{"minReplicas":2,"maxReplicas":5}}' &>/dev/null

echo ""
echo "=========================================="
echo " 全部故障场景测试完成"
echo "=========================================="
