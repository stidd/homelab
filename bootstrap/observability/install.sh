#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
OBSERVABILITY_NAMESPACE="${OBSERVABILITY_NAMESPACE:-observability}"
OBSERVABILITY_HELM_TIMEOUT="${OBSERVABILITY_HELM_TIMEOUT:-15m}"
GRAFANA_ADMIN_PASSWORD="${GRAFANA_ADMIN_PASSWORD:-admin}"
KUBE_PROMETHEUS_STACK_VERSION="${KUBE_PROMETHEUS_STACK_VERSION:-}"
LOKI_VERSION="${LOKI_VERSION:-}"
K8S_MONITORING_VERSION="${K8S_MONITORING_VERSION:-}"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
helm repo add grafana https://grafana.github.io/helm-charts 2>/dev/null || true
helm repo add grafana-community https://grafana-community.github.io/helm-charts 2>/dev/null || true
helm repo update

kubectl create namespace "${OBSERVABILITY_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

if [[ -n "${KUBE_PROMETHEUS_STACK_VERSION}" ]]; then
  helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
    --version "${KUBE_PROMETHEUS_STACK_VERSION}" \
    --namespace "${OBSERVABILITY_NAMESPACE}" \
    --create-namespace \
    --values "${SCRIPT_DIR}/values-kube-prometheus-stack.yaml" \
    --set grafana.adminPassword="${GRAFANA_ADMIN_PASSWORD}" \
    --timeout "${OBSERVABILITY_HELM_TIMEOUT}" \
    --wait
else
  helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
    --namespace "${OBSERVABILITY_NAMESPACE}" \
    --create-namespace \
    --values "${SCRIPT_DIR}/values-kube-prometheus-stack.yaml" \
    --set grafana.adminPassword="${GRAFANA_ADMIN_PASSWORD}" \
    --timeout "${OBSERVABILITY_HELM_TIMEOUT}" \
    --wait
fi

if [[ -n "${LOKI_VERSION}" ]]; then
  helm upgrade --install loki grafana-community/loki \
    --version "${LOKI_VERSION}" \
    --namespace "${OBSERVABILITY_NAMESPACE}" \
    --create-namespace \
    --values "${SCRIPT_DIR}/values-loki.yaml" \
    --timeout "${OBSERVABILITY_HELM_TIMEOUT}" \
    --wait
else
  helm upgrade --install loki grafana-community/loki \
    --namespace "${OBSERVABILITY_NAMESPACE}" \
    --create-namespace \
    --values "${SCRIPT_DIR}/values-loki.yaml" \
    --timeout "${OBSERVABILITY_HELM_TIMEOUT}" \
    --wait
fi

if [[ -n "${K8S_MONITORING_VERSION}" ]]; then
  helm upgrade --install k8s-monitoring grafana/k8s-monitoring \
    --version "${K8S_MONITORING_VERSION}" \
    --namespace "${OBSERVABILITY_NAMESPACE}" \
    --create-namespace \
    --values "${SCRIPT_DIR}/values-k8s-monitoring.yaml" \
    --timeout "${OBSERVABILITY_HELM_TIMEOUT}" \
    --wait
else
  helm upgrade --install k8s-monitoring grafana/k8s-monitoring \
    --namespace "${OBSERVABILITY_NAMESPACE}" \
    --create-namespace \
    --values "${SCRIPT_DIR}/values-k8s-monitoring.yaml" \
    --timeout "${OBSERVABILITY_HELM_TIMEOUT}" \
    --wait
fi

kubectl -n "${OBSERVABILITY_NAMESPACE}" rollout status deploy/kube-prometheus-stack-grafana --timeout="${OBSERVABILITY_HELM_TIMEOUT}"
kubectl apply -f "${REPO_ROOT}/clusters/hp-k3s/platform/observability/grafana-route.yaml"

echo "Observability installed behind Istio"
echo "Open: https://grafana.steventidd.com"
echo "Grafana username: admin"
echo "Grafana password: value provided with GRAFANA_ADMIN_PASSWORD"
