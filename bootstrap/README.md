# Homelab Bootstrap

This directory bootstraps the cluster to a state where GitOps (Fleet) can take
over.

## Platform Core

Use this to establish the shared ingress path before installing Rancher:

```bash
./platform-core/run.sh
```

What it installs:

1. cert-manager
2. Gateway API CRDs
3. Istio ambient core
4. Istio `platform-gateway` on `192.168.4.60`
5. `whoami.steventidd.com` test route

Optional LAN DNS bootstrap:

```bash
./dns/install.sh
```

This deploys a separate CoreDNS service at `192.168.4.61` for homelab client
DNS and resolves `*.steventidd.com` to `192.168.4.60`.

Optional TLS bootstrap:

```bash
./tls/install.sh
```

This creates a direct self-signed wildcard certificate for `*.steventidd.com`
and adds an HTTPS listener to the shared Istio Gateway.

Validation:

```bash
dig @192.168.4.61 whoami.steventidd.com
curl http://whoami.steventidd.com
curl -k https://whoami.steventidd.com
```

## Full Bootstrap Draft

The older full bootstrap flow is still a working draft for Rancher and Fleet.
It should be revised before use so Rancher is exposed through Istio instead of
assuming a default Ingress controller.

## What this does
1. Installs cert-manager
2. Installs Rancher
3. Registers GitHub repo with Fleet

## Requirements
- K3s cluster already deployed
- kubeconfig configured
- Helm installed

## Run

Platform core:

```bash
cd bootstrap
./platform-core/run.sh
```

Full bootstrap draft:

```bash
cd bootstrap
./run.sh
```

Rancher only:

```bash
cd bootstrap
./rancher/install.sh
```

Longhorn only:

```bash
cd bootstrap
./longhorn/install.sh
```

Observability only:

```bash
cd bootstrap
GRAFANA_ADMIN_PASSWORD='change-me' ./observability/install.sh
```

After completion:

- Access Rancher at https://rancher.steventidd.com
- Access Grafana at https://grafana.steventidd.com
- Login with bootstrap password
- Fleet will begin reconciling the repo
