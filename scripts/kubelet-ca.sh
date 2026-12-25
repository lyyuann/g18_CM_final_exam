#!/usr/bin/env bash
set -euo pipefail
[[ $(kubectl config current-context) == minikube ]] || { echo "Expected default minikube context" >&2; exit 1; }
cert=$(mktemp)
trap 'rm -f "$cert"' EXIT
minikube ssh -- 'sudo cat /var/lib/kubelet/pki/kubelet.crt' |
    tr -d '\r' | sed -n '/^-----BEGIN CERTIFICATE-----$/,/^-----END CERTIFICATE-----$/p' > "$cert"
node=$(minikube ip)
timeout 15 openssl s_client -connect "$node:10250" -servername minikube -verify_hostname minikube \
    -verify_return_error -CAfile "$cert" </dev/null >/dev/null
kubectl -n task-service create configmap kubelet-ca --from-file=ca.crt="$cert" --dry-run=client -o yaml |
    kubectl apply -f -
