#!/bin/bash
# 将 grafana-dashboard.json 加载为 ConfigMap（供 Grafana provisioning 使用）
kubectl create configmap grafana-dashboard-json \
  --from-file=task-service.json=grafana-dashboard.json \
  -n task-service \
  --dry-run=client -o yaml | kubectl apply -f -
echo "OK - Grafana dashboard ConfigMap created"
