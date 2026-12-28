#!/usr/bin/env bash
# Sets up a kind cluster and tests that updating a ConfigMap makes nginx reload its configuration.
# Requires docker, kind and kubectl.
set -euo pipefail
cd "$(dirname "$0")/.."

cluster=${CLUSTER:-config-reloader-sidecar-e2e}
image=config-reloader-sidecar:e2e
tmp=$(mktemp -d)
export KUBECONFIG=$tmp/kubeconfig # leave the user's own kubeconfig alone

# Refuse to reuse, and later delete, a cluster we didn't create
if grep -qx "$cluster" <<<"$(kind get clusters 2>/dev/null)"; then
  echo "$(date +%T) cluster $cluster already exists; delete it with: kind delete cluster --name $cluster" >&2
  exit 1
fi

cleanup() {
  status=$?
  if [ $status -ne 0 ]; then
    echo "$(date +%T) --- FAILURE, see state"
    kubectl describe pod nginx || true
    kubectl logs nginx --all-containers --prefix || true
  fi
  kind delete cluster --name "$cluster" || true
  rm -rf "$tmp"
  exit $status
}
trap cleanup EXIT

wait_for_response() {
  for _ in $(seq 60); do
    response=$(kubectl get --raw /api/v1/namespaces/default/pods/nginx:8080/proxy/ 2>&1) || true
    [ "$response" = "$1" ] && echo "$(date +%T) --- nginx serves $1" && return
    sleep 1
  done
  echo "$(date +%T) timed out waiting for nginx to serve $1, last response: $response" >&2
  return 1
}

docker build --load -t "$image" . &
build=$!
kind create cluster --name "$cluster" --config test/kind.yaml --wait 2m
wait $build
kind load docker-image "$image" --name "$cluster"

kubectl wait --for=create serviceaccount/default --timeout=60s
kubectl apply -f test/pod.yaml
kubectl wait --for=condition=Ready pod/nginx --timeout=120s
wait_for_response config-v1

sed 's/config-v1/config-v2/' test/pod.yaml | kubectl apply -f -
wait_for_response config-v2

# The new config must come from a reload, not from a restarted container
restarts=$(kubectl get pod nginx -o jsonpath='{.status.containerStatuses[*].restartCount}')
if [ "$restarts" != "0 0" ]; then
  echo "$(date +%T) expected no container restarts, got: $restarts" >&2
  exit 1
fi
echo "$(date +%T) --- SUCCESS"
