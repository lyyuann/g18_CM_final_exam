#!/bin/bash
# ============================================================
# 部署验证脚本
# 用法：bash verify.sh
# ============================================================

echo "=========================================="
echo " 部署结果验证"
echo "=========================================="

PASS=0
FAIL=0

check() {
    local name="$1"
    local cmd="$2"
    printf "  [%-35s] " "$name"
    if eval "$cmd" > /dev/null 2>&1; then
        echo "PASS"
        PASS=$((PASS+1))
    else
        echo "FAIL"
        FAIL=$((FAIL+1))
    fi
}

echo ""
echo "--- 基础状态 ---"
check "Namespace 存在" "kubectl get ns task-service"
check "Deployment 就绪" "kubectl get deploy task-service -n task-service -o jsonpath='{.status.readyReplicas}' | grep -q '[1-9]'"
check "Service 存在" "kubectl get svc task-service -n task-service"
check "HPA 已创建" "kubectl get hpa task-service-hpa -n task-service"

echo ""
echo "--- 监控栈 ---"
check "Prometheus Pod Running" "kubectl get pod -l app=prometheus -n task-service -o jsonpath='{.items[0].status.phase}' | grep -q Running"
check "Grafana Pod Running" "kubectl get pod -l app=grafana -n task-service -o jsonpath='{.items[0].status.phase}' | grep -q Running"
check "kube-state-metrics Running" "kubectl get pod -l app=kube-state-metrics -n task-service -o jsonpath='{.items[0].status.phase}' | grep -q Running"

echo ""
echo "--- 应用连通性 ---"
# port-forward 方式测试
kubectl port-forward svc/task-service 18080:80 -n task-service &>/dev/null &
PF_PID=$!
sleep 3

check "API 根路径可达" "curl -sf http://localhost:18080/ | grep -q task-service"
check "Prometheus 指标端点" "curl -sf http://localhost:18080/actuator/prometheus | head -1 | grep -q '#'"
check "Health 端点" "curl -sf http://localhost:18080/actuator/health | grep -q UP"
check "CRUD - 创建任务" "curl -sf -X POST http://localhost:18080/api/tasks -H 'Content-Type: application/json' -d '{\"title\":\"test-task\",\"priority\":1}' | grep -q test-task"
check "CRUD - 查询列表" "curl -sf http://localhost:18080/api/tasks | grep -q test-task"

kill $PF_PID 2>/dev/null

echo ""
echo "--- 持久化验证（PVC + h2-server）---"
MARK="persist-$(date +%s)"
kubectl port-forward svc/task-service 18081:80 -n task-service &>/dev/null &
PF_PID=$!
sleep 3

# 创建带唯一标记的任务（数据写入 h2-server → PVC）
curl -sf -X POST http://localhost:18081/api/tasks -H 'Content-Type: application/json' -d "{\"title\":\"$MARK\"}" > /dev/null
kill $PF_PID 2>/dev/null

# 删除全部应用 Pod（默认优雅停机），等待 Deployment 重建
kubectl delete pod -l app=task-service -n task-service 2>/dev/null
kubectl wait --for=condition=ready pod -l app=task-service -n task-service --timeout=90s 2>/dev/null

# 重建后验证标记数据仍存在（真实持久化验证，非仅健康检查）
kubectl port-forward svc/task-service 18082:80 -n task-service &>/dev/null &
PF_PID2=$!
sleep 3
BEFORE_FAIL=$FAIL
check "Pod 重建后数据仍存在（PVC 持久化）" "curl -sf http://localhost:18082/api/tasks | grep -q $MARK"
check "Pod 重建后服务可用" "curl -sf http://localhost:18082/actuator/health | grep -q UP"
if [ $FAIL -gt $BEFORE_FAIL ]; then
    echo "  >>> 数据未持久化！排查步骤："
    echo "      kubectl get pvc -n task-service                                    # PVC 是否 Bound"
    echo "      kubectl logs deployment/h2-server -n task-service                  # 数据库日志"
    echo "      kubectl get configmap task-service-config -n task-service -o yaml  # DB_URL 是否为 tcp 模式"
fi
kill $PF_PID2 2>/dev/null

echo ""
echo "--- Grafana 可达 ---"
check "Grafana HTTP 响应" "minikube nodeport-test 2>/dev/null || curl -sf http://$(minikube ip):30300/api/health 2>/dev/null | grep -q OK"

echo ""
echo "--- 新增能力检查 ---"
check "PVC task-db-data 已绑定(Bound)" "kubectl get pvc task-db-data -n task-service -o jsonpath='{.status.phase}' | grep -q Bound"
check "h2-server 数据库运行中" "kubectl get pod -l app=h2-server -n task-service -o jsonpath='{.items[0].status.phase}' | grep -q Running"
check "securityContext: runAsNonRoot 生效" "kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.securityContext.runAsNonRoot}' | grep -q true"
check "Secret 被 Deployment 引用(secretRef)" "kubectl get deploy task-service -n task-service -o jsonpath='{.spec.template.spec.containers[0].envFrom[*].secretRef.name}' | grep -q task-service-secrets"
check "HPA 指标就绪(TARGETS 非 unknown)" "! kubectl get hpa task-service-hpa -n task-service --no-headers 2>/dev/null | grep -q unknown"

echo ""
echo "--- 版本观测点 ---"
kubectl port-forward svc/task-service 18083:80 -n task-service &>/dev/null &
PF_VER=$!
sleep 3
check "版本端点可辨识(/actuator/info)" "curl -sf http://localhost:18083/actuator/info | grep -q version"
kill $PF_VER 2>/dev/null

echo ""
echo "=========================================="
echo " 结果: ${PASS} PASS / ${FAIL} FAIL"
echo "=========================================="
[ $FAIL -eq 0 ] && echo "全部通过！" || echo "有失败项，请检查上方输出"
exit $FAIL
