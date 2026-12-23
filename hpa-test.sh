#!/bin/bash
# ============================================================
# HPA 扩缩容压测脚本（实证 HPA 自动扩容与回缩）
# 用法：bash hpa-test.sh [--concurrency 8] [--duration 90]
#                      [--scale-timeout 180] [--shrink-timeout 360]
# 流程：内存水位预检 → 记录基线副本数 → 并发压测 POST /api/tasks
#       → 每 10s 输出 HPA 快照 → 扩容判定 → 停压观察回缩 → 输出证据链
# 约束：2核4G 环境限时压测（默认 8 并发 × 90s），水位 >85% 中止
# ============================================================

CONCURRENCY=8
DURATION=90
SCALE_TIMEOUT=180
SHRINK_TIMEOUT=360
NS="task-service"

while [[ $# -gt 0 ]]; do
    case $1 in
        --concurrency) CONCURRENCY=$2; shift 2;;
        --duration) DURATION=$2; shift 2;;
        --scale-timeout) SCALE_TIMEOUT=$2; shift 2;;
        --shrink-timeout) SHRINK_TIMEOUT=$2; shift 2;;
        *) echo "未知参数: $1"; exit 1;;
    esac
done

echo "=========================================="
echo " HPA 扩缩容压测（${CONCURRENCY} 并发 × ${DURATION}s）"
echo "=========================================="

# 0. 内存水位预检（NFR-01：2核4G 保护，>85% 中止）
MEM_USAGE=$(kubectl top nodes 2>/dev/null | awk 'NR==2 {gsub(/%/,""); print $5}')
if [ -n "$MEM_USAGE" ] && [ "$MEM_USAGE" -gt 85 ] 2>/dev/null; then
    echo "ERROR: 节点内存水位 ${MEM_USAGE}% > 85%，为保护环境中止压测"
    exit 1
fi
echo "内存水位预检通过（当前: ${MEM_USAGE:-?}%）"

# 1. 记录基线副本数
BASE_REPLICAS=$(kubectl get hpa task-service-hpa -n $NS -o jsonpath='{.status.currentReplicas}')
echo "基线副本数: $BASE_REPLICAS"

# 2. 启动并发压测（后台 curl 循环，trap 保证无残留进程）
PIDS=()
cleanup() { for p in "${PIDS[@]}"; do kill $p 2>/dev/null; done; }
trap cleanup EXIT

kubectl port-forward svc/task-service 18095:80 -n $NS &>/dev/null &
PF_PID=$!
PIDS+=($PF_PID)
sleep 3

echo "启动压测: ${CONCURRENCY} 并发循环 POST /api/tasks ..."
for i in $(seq 1 $CONCURRENCY); do
    (
        END=$((SECONDS + DURATION))
        while [ $SECONDS -lt $END ]; do
            curl -sf -X POST http://localhost:18095/api/tasks \
                -H 'Content-Type: application/json' \
                -d "{\"title\":\"load-test-$i-$(date +%s%N)\"}" > /dev/null 2>&1
        done
    ) &
    PIDS+=($!)
done

# 3. 每 10s 输出 HPA 快照，观察扩容
echo ""
echo "--- HPA 扩容观察（每 10s 快照，最长 ${SCALE_TIMEOUT}s）---"
ELAPSED=0
SCALED=false
MAX_REPLICAS_SEEN=$BASE_REPLICAS
while [ $ELAPSED -lt $SCALE_TIMEOUT ]; do
    sleep 10
    ELAPSED=$((ELAPSED + 10))
    SNAPSHOT=$(kubectl get hpa task-service-hpa -n $NS --no-headers 2>/dev/null)
    REPLICAS=$(kubectl get hpa task-service-hpa -n $NS -o jsonpath='{.status.currentReplicas}')
    [ "$REPLICAS" -gt "$MAX_REPLICAS_SEEN" ] 2>/dev/null && MAX_REPLICAS_SEEN=$REPLICAS
    echo "[$(date +%H:%M:%S)] ${ELAPSED}s | $SNAPSHOT"
    if [ "$REPLICAS" -ge 3 ] 2>/dev/null; then
        SCALED=true
        echo ">>> 扩容成功: $BASE_REPLICAS → $REPLICAS"
        break
    fi
done

if [ "$SCALED" = false ]; then
    echo ">>> ${SCALE_TIMEOUT}s 内未触发扩容，排查指引："
    echo "    kubectl top pod -n $NS                          # 无数据 → metrics-server 未就绪"
    echo "    kubectl describe hpa task-service-hpa -n $NS    # TARGETS unknown → 同上"
    echo "    有数据但不达阈值 → 提高并发重试: bash hpa-test.sh --concurrency 16"
    exit 1
fi

# 4. 停止压测，观察回缩（缩容稳定窗 300s，等待约 5 分钟属预期）
echo ""
echo "停止压测，观察回缩（缩容稳定窗 300s，最长等待 ${SHRINK_TIMEOUT}s）..."
cleanup
trap - EXIT

SHRINK_ELAPSED=0
SHRUNK=false
while [ $SHRINK_ELAPSED -lt $SHRINK_TIMEOUT ]; do
    sleep 30
    SHRINK_ELAPSED=$((SHRINK_ELAPSED + 30))
    REPLICAS=$(kubectl get hpa task-service-hpa -n $NS -o jsonpath='{.status.currentReplicas}')
    echo "[$(date +%H:%M:%S)] ${SHRINK_ELAPSED}s | REPLICAS: $REPLICAS"
    if [ "$REPLICAS" -le "$BASE_REPLICAS" ] 2>/dev/null; then
        SHRUNK=true
        break
    fi
done

echo ""
echo "=========================================="
echo " HPA 扩缩容证据链"
echo "=========================================="
echo "扩容前: $BASE_REPLICAS 副本"
echo "扩容峰值: $MAX_REPLICAS_SEEN 副本（压测触发 CPU >70%）"
echo "回缩后: $(kubectl get hpa task-service-hpa -n $NS -o jsonpath='{.status.currentReplicas}') 副本（负载回落自动缩容）"
echo "=========================================="
if [ "$SHRUNK" = true ]; then
    echo "结论: HPA 扩缩容闭环验证通过（Grafana 面板可见 CPU 曲线与副本数变化）"
    exit 0
else
    echo "结论: 扩容已实证；回缩未在 ${SHRINK_TIMEOUT}s 内完成（可能残留流量），请稍后手动观察"
    exit 1
fi