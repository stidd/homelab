# Observability

Metrics, dashboards, logs, and eventually mesh visibility.

## Purpose

Observability should be in place before enforcing broad mesh security policies.
It should help answer which services are talking, whether mTLS is active, and
which policy blocked a request.

## First Milestone

The first milestone is intentionally small and practical:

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

Fleet should manage the route layer after the bootstrap install is healthy.
Add this path to `bootstrap/fleet/gitrepo.yaml` after validation:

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

curl -I http://grafana.steventidd.com
curl -k https://grafana.steventidd.com
```

Inside Grafana, confirm:

- The default Prometheus datasource works.
- The Loki datasource is present.
- Cluster dashboards show node and workload metrics.
- Explore can query pod logs from Loki.

## Notes

Promtail is not part of this design. Grafana marks Promtail as end of life as of
March 2, 2026, so this cluster should start with Alloy for log collection.

Future milestones can add Kiali, Tempo tracing, Alertmanager receivers, and
Istio-specific dashboards once the baseline metrics and logs are boring.
