# Paperless-ngx

Local Helm chart for Paperless-ngx with app-owned PostgreSQL and Redis.

## Shape

- Namespace: `paperless`
- URL: `https://paperless.steventidd.com`
- App image: `ghcr.io/paperless-ngx/paperless-ngx:2.20.15`
- PostgreSQL: app-owned `postgres:17-alpine`
- Redis: app-owned `redis:7-alpine`
- Storage: Longhorn-backed PVCs
- Exposure: Gateway API through the shared Istio `platform-gateway`

## Storage

| PVC | Size | Purpose |
| --- | ---: | --- |
| `paperless-data` | `5Gi` | App data and search/index state |
| `paperless-media` | `25Gi` | Original and archived documents |
| `paperless-consume` | `5Gi` | Document ingest folder |
| `paperless-export` | `5Gi` | Export folder |
| `data-paperless-postgres-0` | `5Gi` | PostgreSQL data |
| `paperless-redis` | `1Gi` | Redis append-only data |

The `paperless-media` and PostgreSQL PVCs are the most important backup targets.

## Secret

Create the Secret before installing the chart. Do not commit real credentials.

```bash
kubectl create namespace paperless --dry-run=client -o yaml | kubectl apply -f -

kubectl create secret generic paperless-secrets -n paperless \
  --from-literal=PAPERLESS_SECRET_KEY="$(openssl rand -base64 48)" \
  --from-literal=PAPERLESS_ADMIN_USER="admin" \
  --from-literal=PAPERLESS_ADMIN_PASSWORD="change-me" \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -base64 32)"
```

## Render

```bash
helm template paperless ./clusters/hp-k3s/apps/paperless
```

## Install Manually

Fleet should eventually install this chart, but a manual first install is useful
for validation:

```bash
helm upgrade --install paperless ./clusters/hp-k3s/apps/paperless \
  --namespace paperless \
  --create-namespace \
  --wait
```

## Validate

```bash
kubectl get pods -n paperless
kubectl get pvc -n paperless
kubectl get httproute -n paperless

curl -I http://paperless.steventidd.com
curl -k https://paperless.steventidd.com
```

## Notes

Paperless uses `PAPERLESS_URL` for reverse-proxy host settings, Redis for
background processing, and PostgreSQL when `PAPERLESS_DBHOST` is set.

Sources:

- https://docs.paperless-ngx.com/
- https://docs.paperless-ngx.com/configuration/
- https://docs.paperless-ngx.com/setup/
