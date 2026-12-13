# Gitea

Gitea is deployed by Fleet from this local wrapper Helm chart. The wrapper pins the upstream Gitea chart and adds routes for the shared Istio gateway. The GitRepo continues to use GitHub as its source.

## Deployment

- Namespace: `gitea` (created separately)
- URL: `https://gitea.steventidd.com`
- Git access: HTTPS; Gitea SSH is disabled
- Public registration: disabled
- Storage: 10 GiB Longhorn PVC for Gitea data and 5 GiB Longhorn PVC for the dedicated PostgreSQL instance
- Cache and queue: Gitea's built-in providers; no Valkey deployment

The HTTPS route uses the `istio-ingress/platform-gateway` listener and its wildcard certificate. Clients must resolve `gitea.steventidd.com` to the gateway and trust the certificate. HTTP redirects to HTTPS.

## Prerequisites and secrets

Install Fleet, Longhorn, and the shared gateway before deploying. Check that `kubectl` points at the intended cluster and that the existing prerequisites are available:

```bash
kubectl config current-context
kubectl get nodes
kubectl get storageclass longhorn
kubectl -n istio-ingress get gateway platform-gateway
kubectl -n fleet-local get gitrepo homelab
```

Create the `gitea` namespace and the following secrets **before** Fleet reconciles the bundle. Do not commit real credentials to Git.

1. Create `gitea-admin` in the `gitea` namespace with keys `username` and `password`. Choose an administrator username and a strong password. The email address is configured in `values.yaml`; the chart sets the initial password only and does not reset it on later deployments.
2. Create `gitea-helm-values` in the `gitea` namespace with a `values.yaml` key containing the following YAML. Replace the placeholder with a unique, strong database password:

   ```yaml
   gitea:
     postgresql:
       global:
         postgresql:
           auth:
             password: "<database-password>"
   ```

   Fleet reads this value from the downstream secret and merges it into the Helm values. The chart uses the same password for PostgreSQL and Gitea. The rendered chart and Helm release data also contain this credential; restrict access to cluster secrets and Helm release data.

For example, prepare private files **outside the repository**, then apply the administrator Secret manifest and create the Helm values Secret from its file:

```bash
kubectl create namespace gitea
kubectl apply -f /path/to/private/gitea-admin-secret.yaml
kubectl -n gitea create secret generic gitea-helm-values \
  --from-file=values.yaml=/path/to/private/gitea-secret-values.yaml
```

Alternatively, the namespace and administrator Secret can be created with these first-deployment commands (replace `change-me` with a strong password):

```bash
kubectl create namespace gitea
kubectl -n gitea create secret generic gitea-admin \
  --from-literal=username='gitea_admin' \
  --from-literal=password='change-me'
```

This is an alternative to applying the administrator manifest above; do not run both creation methods. A literal password may be recorded in shell history or visible in process arguments.

The administrator manifest has this shape, with placeholders replaced in the private copy:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: gitea-admin
  namespace: gitea
type: Opaque
stringData:
  username: "<administrator-username>"
  password: "<administrator-password>"
```

Verify that the namespace and both Secrets exist without displaying their contents:

```bash
kubectl get namespace gitea
kubectl -n gitea get secret gitea-admin gitea-helm-values
```

The creation commands above are for a first deployment; they will report an error if the namespace or Secrets already exist. On an existing installation, do not recreate secrets or change the database password without coordinating the change with the existing database. Back up and preserve the credentials and Gitea configuration needed for recovery.

## Render and deploy

From the repository root, fetch the pinned chart dependency if it is not already available and render with a **test** password:

```bash
helm dependency update clusters/hp-k3s/apps/gitea
helm lint clusters/hp-k3s/apps/gitea
helm template gitea clusters/hp-k3s/apps/gitea \
  --namespace gitea \
  --set gitea.postgresql.global.postgresql.auth.password=TEST_ONLY
```

Do not save or share renders containing real credentials. Review the rendered storage, services, and routes before changing the chart. Commit and push changes to GitHub; Fleet watches `clusters/hp-k3s/apps/gitea` through the `homelab` GitRepo. If registering the path for the first time, add it to `bootstrap/fleet/gitrepo.yaml`, push the commit, and apply the updated GitRepo manifest:

```bash
kubectl apply -f bootstrap/fleet/gitrepo.yaml
```

Subsequent changes within the already-registered path do not require reapplying the GitRepo manifest.

## Validate

```bash
kubectl -n fleet-local get gitrepo homelab
kubectl -n fleet-local get bundle homelab-clusters-hp-k3s-apps-gitea
kubectl -n gitea get pods,pvc,svc,httproute
kubectl -n gitea describe httproute gitea
curl -I http://gitea.steventidd.com
curl -I https://gitea.steventidd.com
```

Confirm the HTTP redirect, HTTPS route and administrator login, then create a private test repository and clone, push, and pull over HTTPS. The Fleet comparison rule in `fleet.yaml` filters the Kubernetes-defaulted TCP protocol on the PostgreSQL NetworkPolicy; it does not alter the policy.

## Recovery

Before relying on Gitea for important repositories, configure independent backups of Gitea's data volume, a consistent PostgreSQL backup, and the required configuration and secrets. Test restoring them together. Longhorn replicas provide availability but are not independent backups. Monitor PVC and node filesystem usage; the Longhorn storage class can expand claims but existing PVCs cannot be shrunk in place.
