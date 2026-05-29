# Observability

Metrics, dashboards, logs, and eventually mesh visibility.

## Purpose

Observability should be in place before enforcing broad mesh security policies.
It should help answer which services are talking, whether mTLS is active, and
which policy blocked a request.

## First Milestone

The first milestone is complete and intentionally small:

- `kube-prometheus-stack` for Prometheus, Alertmanager, Grafana, node metrics,
  Kubernetes object metrics, and Prometheus Operator CRDs.
- Loki in monolithic mode for cluster logs.
- Grafana Alloy through the `k8s-monitoring` Helm chart for pod logs and
  Kubernetes events.
- A Gateway API route for `https://grafana.steventidd.com`.

Only Grafana is exposed through Istio. Prometheus, Alertmanager, Loki, and Alloy
stay internal to the cluster.

## Bootstrap

The Helm-installed observability stack is bootstrap-managed:

```bash
cd bootstrap
GRAFANA_ADMIN_PASSWORD='change-me' ./observability/install.sh
```

The script supports optional chart pins:

```bash
KUBE_PROMETHEUS_STACK_VERSION='x.y.z' \
LOKI_VERSION='x.y.z' \
K8S_MONITORING_VERSION='x.y.z' \
GRAFANA_ADMIN_PASSWORD='change-me' \
./observability/install.sh
```

For the first install, it is acceptable to omit the pins, validate the resulting
stack, then record the working chart versions from `helm list -n observability`.

Current validated versions:

| Release | Chart | App |
| --- | --- | --- |
| `kube-prometheus-stack` | `kube-prometheus-stack-86.0.1` | `v0.91.0` |
| `loki` | `loki-17.1.3` | `3.7.2` |
| `k8s-monitoring` | `k8s-monitoring-4.1.3` | `4.1.3` |
| `k8s-monitoring-alloy-logs` | `alloy-1.8.1` | `v1.16.1` |
| `k8s-monitoring-alloy-singleton` | `alloy-1.8.1` | `v1.16.1` |

The script installs into the `observability` namespace and uses Longhorn-backed
PVCs:

- Grafana: `5Gi`
- Prometheus: `30Gi`
- Alertmanager: `2Gi`
- Loki filesystem storage: `10Gi`

Loki is intentionally using filesystem storage for this first milestone:

```text
Pods -> Alloy -> Loki -> Longhorn PVC
```

That keeps the logging path small and avoids introducing an object storage
service before the cluster actually needs one.

## Fleet

Fleet manages the route layer after the bootstrap install is healthy. The active
Fleet path is:

```text
clusters/hp-k3s/platform/observability
```

This path owns:

- `grafana.steventidd.com` HTTPS route
- HTTP to HTTPS redirect

## Validation

```bash
kubectl get pods -n observability
kubectl get pvc -n observability
kubectl get httproute -n observability
kubectl get alertmanager -n observability
kubectl get prometheusrule -n observability
helm list -n observability

curl -I http://grafana.steventidd.com
curl -k https://grafana.steventidd.com
```

Inside Grafana, confirm:

- The Prometheus datasource successfully queries the Prometheus API.
- The Loki datasource connects and can query labels/logs.
- The Alertmanager datasource connects successfully.
- Cluster dashboards show node and workload metrics.
- Explore can query pod logs from Loki.

Known good smoke-test queries:

```promql
up
```

```logql
{namespace="observability"}
```

Current validation results:

- Alertmanager `kube-prometheus-stack-alertmanager` is ready and reconciled.
- PrometheusRule resources are present for Kubernetes, node, kubelet,
  Alertmanager, Prometheus, and operator alerting/recording rules.
- Grafana datasource checks passed for Prometheus, Loki, and Alertmanager.

## Notes

Promtail is not part of this design. Grafana marks Promtail as end of life as of
March 2, 2026, so this cluster should start with Alloy for log collection.

Future milestones can add Kiali, Tempo tracing, Alertmanager receivers, and
Istio-specific dashboards once the baseline metrics and logs are boring.
