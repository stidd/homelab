# hp-k3s Apps

Application manifests managed by Fleet.

Apps in this directory should be safe for Fleet to reconcile repeatedly.

Current apps:

- `paperless`: Paperless-ngx local Helm chart with app-owned PostgreSQL and
  Redis.
- `gitea`: git repository 
