#!/usr/bin/env bash
set -euo pipefail
k() { kubectl -n task-service "$@"; }
get() { k get --raw "/api/v1/namespaces/task-service/services/$1/proxy/$2"; }
if [[ ${1:-} == metrics ]]; then
    for metric in container_cpu_usage_seconds_total container_memory_working_set_bytes; do
        query="count($metric{job=\"kubernetes-cadvisor\",namespace=\"task-service\",pod=~\"task-service-.+\",container=\"\"})"
        encoded=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$query")
        get prometheus:9090 "api/v1/query?query=$encoded" | python3 -c '
import sys,json
r=json.load(sys.stdin)["data"]["result"]
if not r or float(r[0]["value"][1])<1: sys.exit("No app samples; inspect Prometheus Targets and kubelet TLS/RBAC")
print(sys.argv[1], "series:", r[0]["value"][1])' "$metric"
    done
    exit 0
fi
[[ ${1:-} == restart-db && ${2:-} == --confirm ]] || { echo "Use metrics or restart-db --confirm"; exit 2; }
echo "Context: $(kubectl config current-context)"
case $(k get cm task-service-config -o jsonpath='{.data.DB_DRIVER}') in
    org.h2.Driver) db=h2-server; pvc=task-db-data ;;
    com.mysql.cj.jdbc.Driver) db=mysql; pvc=mysql-data ;;
    *) exit 1 ;;
esac
pod() { k get pods -l "app=$db" -o jsonpath='{.items[*].metadata.uid}'; }
volume() { k get pvc "$pvc" -o jsonpath='{.status.phase}:{.metadata.uid}:{.spec.volumeName}'; }
k rollout status deployment/task-service --timeout=180s
k rollout status deployment/"$db" --timeout=180s
before=$(pod)
claim=$(volume)
[[ "$before" =~ ^[a-z0-9-]+$ && "$claim" =~ ^Bound:.+:.+$ ]] || exit 1
mark="pvc-$(date +%s)-$RANDOM"
kubectl -n task-service port-forward --address 127.0.0.1 svc/task-service 18088:80 &
pf=$!
trap 'kill "$pf" 2>/dev/null || true' EXIT
url=http://127.0.0.1:18088
for attempt in {1..20}; do
    sleep 1
    kill -0 "$pf"
    if curl -fs --max-time 2 "$url/actuator/health" >/dev/null; then break; fi
done
kill -0 "$pf"
payload=$(printf '{"title":"%s","priority":1}' "$mark")
response=$(curl -fsS --max-time 15 -H 'Content-Type: application/json' -d "$payload" "$url/api/tasks")
id=$(python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])' <<<"$response")
[[ "$id" =~ ^[0-9]+$ ]] || exit 1
readback() {
    get task-service:80 "api/tasks/$id" | python3 -c 'import sys,json;sys.exit(json.load(sys.stdin)["title"]!=sys.argv[1])' "$mark"
}
readback
echo "db=$db old=$before pvc=$claim task=$id title=$mark"
k rollout restart deployment/"$db"
k rollout status deployment/"$db" --timeout=240s
after=$(pod)
[[ "$after" =~ ^[a-z0-9-]+$ && "$before" != "$after" && "$claim" == "$(volume)" ]] || { echo "Pod/PVC identity check failed"; exit 1; }
for attempt in {1..24}; do
    if readback 2>/dev/null; then echo "PASS new=$after pvc=$claim task=$id title=$mark"; exit 0; fi
    sleep 5
done
echo "FAIL: cannot read original task after restart" >&2
exit 1
