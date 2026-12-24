#!/bin/bash
# ============================================================
# 凭据生成脚本：创建 K8s Secret（task-service-secrets）
# 真实凭据不入 Git 仓库（仓库仅保留 02-secret.example.yaml 键契约模板）
#
# 用法：
#   交互模式：  bash scripts/create-secret.sh
#   非交互模式：DB_USERNAME=x DB_PASSWORD=y GRAFANA_ADMIN_PASSWORD=z \
#              bash scripts/create-secret.sh --non-interactive
#
# 键契约（与 02-secret.example.yaml 一致）：
#   DB_USERNAME             - 数据库用户名（h2 模式预留，MySQL 模式生效）
#   DB_PASSWORD             - 数据库密码（MySQL 模式作为 root 密码）
#   GRAFANA_ADMIN_PASSWORD  - Grafana 管理员密码（经 __FILE 机制注入）
# ============================================================
set -e

NON_INTERACTIVE=false
[ "$1" = "--non-interactive" ] && NON_INTERACTIVE=true

NAMESPACE="task-service"
SECRET_NAME="task-service-secrets"

if [ "$NON_INTERACTIVE" = true ]; then
    # 非交互：从同名环境变量读取
    : "${DB_USERNAME:?环境变量 DB_USERNAME 未设置}"
    : "${DB_PASSWORD:?环境变量 DB_PASSWORD 未设置}"
    : "${GRAFANA_ADMIN_PASSWORD:?环境变量 GRAFANA_ADMIN_PASSWORD 未设置}"
else
    # 交互：read -s 不回显，敏感值不落终端记录
    read -s -p "请输入 DB_USERNAME: " DB_USERNAME; echo ""
    read -s -p "请输入 DB_PASSWORD: " DB_PASSWORD; echo ""
    read -s -p "请输入 GRAFANA_ADMIN_PASSWORD: " GRAFANA_ADMIN_PASSWORD; echo ""
fi

if [ -z "$DB_USERNAME" ] || [ -z "$DB_PASSWORD" ] || [ -z "$GRAFANA_ADMIN_PASSWORD" ]; then
    echo "ERROR: DB_USERNAME / DB_PASSWORD / GRAFANA_ADMIN_PASSWORD 均不能为空"
    exit 1
fi

# 确保命名空间存在
kubectl get ns $NAMESPACE &>/dev/null || kubectl create ns $NAMESPACE

# 幂等：先删后建（重复执行结果一致）
kubectl delete secret $SECRET_NAME -n $NAMESPACE 2>/dev/null || true
kubectl create secret generic $SECRET_NAME -n $NAMESPACE \
    --from-literal=DB_USERNAME="$DB_USERNAME" \
    --from-literal=DB_PASSWORD="$DB_PASSWORD" \
    --from-literal=GRAFANA_ADMIN_PASSWORD="$GRAFANA_ADMIN_PASSWORD"

echo "OK: Secret '$SECRET_NAME' 已创建于命名空间 '$NAMESPACE'"
echo "包含键："
kubectl get secret $SECRET_NAME -n $NAMESPACE -o jsonpath='{.data}' \
    | tr ',' '\n' | grep -o '"[A-Z_]*"' | tr -d '"' | sed 's/^/  - /'