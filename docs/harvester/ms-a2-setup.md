# Minisforum MS-A2 Harvester Setup

This document describes the planned installation of a single-node Harvester
cluster on a Minisforum MS-A2 with 96 GB of RAM. The host will run the virtual
machines for a downstream RKE2 cluster, a single-node RKE2 management cluster
for Rancher, a jump box, and an auxiliary server.

The design uses one physical NIC for both Harvester management and VM traffic.
The NIC carries tagged VLAN 50 traffic through the Netgear switch to the UniFi
Dream Router 7.

See [the homelab VLAN design](../network/vlan-design.md) for the rest of the
network topology.

## Availability Expectations

This is a single-node Harvester deployment. The three downstream RKE2 server
VMs provide redundancy against an individual VM failure, but they share one
physical failure domain. The Rancher management cluster is a single VM and is
not highly available.

An MS-A2 failure, Harvester reboot, storage failure, or Harvester upgrade will
make every hosted VM unavailable. Single-node Harvester also does not provide
live migration or multi-node storage replication.

## Planned Topology

```mermaid
flowchart TD
    UDR[UniFi Dream Router 7<br/>VLAN 50 gateway: 192.168.50.1]
    Switch[Netgear GS308EP<br/>Port 1: UDR trunk<br/>Port 8: MS-A2 trunk]
    Host[Minisforum MS-A2<br/>Harvester node: 192.168.50.10<br/>Harvester VIP: 192.168.50.11]
    VMBridge[Harvester VLAN 50 VM network]
    Masters[3 RKE2 server VMs]
    Workers[3 RKE2 agent VMs]
    RancherMgmt[Single-node RKE2 VM<br/>Rancher management cluster]
    Jump[Jump box]
    Aux[Auxiliary and DNS server]

    UDR <-->|Tagged VLAN 50| Switch
    Switch <-->|Tagged VLAN 50| Host
    Host --> VMBridge
    VMBridge --> Masters
    VMBridge --> Workers
    VMBridge --> RancherMgmt
    VMBridge --> Jump
    VMBridge --> Aux
```

## VLAN and Address Plan

| Setting | Value |
| --- | --- |
| VLAN ID | `50` |
| Name | `Harvester Lab` |
| Subnet | `192.168.50.0/24` |
| Gateway | `192.168.50.1` |
| Broadcast | `192.168.50.255` |
| DHCP pool | `192.168.50.100-192.168.50.199` |
| MTU | `1500` |

Exclude the static infrastructure range from the UniFi DHCP pool.

| Address | Hostname | Purpose |
| --- | --- | --- |
| `192.168.50.10` | `ms-a2` | Harvester node management |
| `192.168.50.11` | `harvester` | Harvester cluster VIP and UI |
| `192.168.50.20` | `dns-harvester` | Auxiliary server and VLAN DNS |
| `192.168.50.21` | `jump` | Administrative jump box |
| `192.168.50.30` | `rke2-api` | RKE2 API and registration VIP |
| `192.168.50.31` | `rke2-master-1` | RKE2 server/control plane |
| `192.168.50.32` | `rke2-master-2` | RKE2 server/control plane |
| `192.168.50.33` | `rke2-master-3` | RKE2 server/control plane |
| `192.168.50.41` | `rke2-worker-1` | RKE2 agent |
| `192.168.50.42` | `rke2-worker-2` | RKE2 agent |
| `192.168.50.43` | `rke2-worker-3` | RKE2 agent |
| `192.168.50.50` | `rke2-ingress` | RKE2 ingress VIP |
| `192.168.50.51-192.168.50.59` | Reserved | Future load-balancer VIPs |
| `192.168.50.60` | `rancher-mgmt` | Single-node RKE2 management cluster and Rancher UI |

## UniFi Network

Create the network on the Dream Router with these initial settings:

```text
Name:                 Harvester Lab
VLAN ID:              50
IPv4 address:         192.168.50.1/24
DHCP mode:            DHCP Server
DHCP range:           192.168.50.100-192.168.50.199
Default gateway:      Auto / 192.168.50.1
DNS server:           Auto during bootstrap
Internet access:      Enabled
Network isolation:    Disabled; use explicit firewall rules
Initial lease time:   3600 seconds
Steady lease time:    86400 seconds
```

Use the UDR for DNS while installing Harvester and bootstrapping the auxiliary
server. After the DNS service is available at `192.168.50.20`, configure VLAN 50
clients to use it. The Harvester host should continue using the UDR or another
external resolver so that it does not depend exclusively on a VM it hosts.

The UniFi port connected to Netgear port 1 must use VLAN 1 as its native network
and allow VLANs 20 and 50 as tagged networks.

## Netgear Switch

This plan assumes:

- Port 1 connects to the Dream Router.
- Ports 2 through 7 are VLAN 20 Lab access ports.
- Port 8 connects to the MS-A2.

Adjust the port numbers if the physical cabling changes.

| Port | Purpose | VLAN 1 | VLAN 20 | VLAN 50 | PVID |
| --- | --- | --- | --- | --- | --- |
| 1 | UDR trunk | Untagged | Tagged | Tagged | `1` |
| 2-7 | Lab access | Excluded | Untagged | Excluded | `20` |
| 8 | MS-A2 trunk | Untagged | Excluded | Tagged | `1` |

The expected PVID table is:

```text
Port 1: 1*, 20, 50
Port 2: 20*
Port 3: 20*
Port 4: 20*
Port 5: 20*
Port 6: 20*
Port 7: 20*
Port 8: 1*, 50
```

The asterisk indicates the PVID used for untagged frames arriving on that port.
Harvester must explicitly tag its management traffic as VLAN 50. Without the
VLAN ID configured during installation, its untagged traffic would enter VLAN
1 through port 8.

## MS-A2 Preparation

Before installing Harvester:

1. Update the MS-A2 firmware if required.
2. Enable AMD-V/SVM hardware virtualization in firmware.
3. Enable IOMMU if PCI passthrough may be used later.
4. Connect one MS-A2 NIC to Netgear port 8.
5. Leave the second NIC disconnected and unconfigured for now.
6. Select the intended Harvester installation and data disks carefully.
7. Confirm that no important data remains on disks Harvester will format.
8. Record the connected NIC's MAC address to make interface selection easier.

The Netgear GS308EP has 1 Gb/s ports, so the MS-A2's 2.5 Gb/s NIC will negotiate
at 1 Gb/s. The second NIC can later be dedicated to VM traffic if the shared
link becomes a bottleneck.

## Harvester Installation

Boot the supported Harvester ISO and create a new cluster. Configure:

```text
Installation mode:    Create a new Harvester cluster
Management interface: NIC connected to Netgear port 8
Management VLAN ID:   50
Node address:          192.168.50.10/24
Default gateway:       192.168.50.1
DNS server:            192.168.50.1
Cluster VIP:           192.168.50.11
MTU:                   1500
```

Use a strong cluster token and node password and store them outside the
repository. Do not commit credentials or Harvester-generated kubeconfig files.

For a single-node installation, ensure that the default Longhorn-backed
Harvester StorageClass uses a replica count of `1`. A replica count of `3`
cannot be satisfied by one physical Harvester node.

After installation, verify:

```text
ping 192.168.50.1
ping 192.168.50.10
ping 192.168.50.11
https://192.168.50.11
```

Perform the tests from a client permitted to reach VLAN 50 by the UDR firewall.

## Harvester VM Network

Harvester management and the VMs will share the same physical NIC, but the VMs
must still be attached to an explicitly configured VM network.

In Harvester, create a VLAN VM network using the built-in `mgmt` cluster
network:

```text
Name:            harvester-vlan50
Type:            VLAN Network
Cluster network: mgmt
VLAN ID:         50
MTU:             1500
```

Attach the downstream RKE2, Rancher management, jump-box, and auxiliary VMs to
`harvester-vlan50`. Avoid adding Harvester's internal Management Network as a
second VM NIC unless a workload specifically requires it. A second NIC can
introduce multiple default routes and make guest connectivity harder to
diagnose.

Initially, allow the VMs to obtain addresses from the UniFi DHCP pool to verify
the network. Then assign the planned infrastructure addresses using cloud-init
or UniFi DHCP reservations.

## Initial VM Resource Plan

Start conservatively and adjust after observing actual utilization.

| VM class | Count | vCPU each | RAM each | Total RAM |
| --- | --- | --- | --- | --- |
| RKE2 servers | 3 | 2-4 | 6 GB | 18 GB |
| RKE2 agents | 3 | 4 | 8 GB | 24 GB |
| Rancher management RKE2 server | 1 | 4 | 8 GB | 8 GB |
| Jump box | 1 | 2 | 2 GB | 2 GB |
| Auxiliary server | 1 | 2 | 4 GB | 4 GB |
| **Total assigned to VMs** | **9** |  |  | **56 GB** |

This leaves approximately 40 GB for Harvester, Longhorn, system workloads,
filesystem cache, and future adjustments. CPU sizing depends on the installed
MS-A2 processor and workload demand. Do not increase guest memory allocations
until Harvester memory pressure and VM working sets have been observed.

The Rancher management VM is intentionally sized below Rancher's published
small-deployment recommendation of 4 vCPU and 16 GB per RKE2 node. The 4 vCPU
and 8 GB profile is a homelab starting point for managing one small downstream
cluster, not a supported production sizing target. Increase it to 12-16 GB if
Rancher, Fleet, monitoring, or management workloads show memory pressure.

## RKE2 Networking

The three RKE2 server nodes use a fixed endpoint at `192.168.50.30`:

```text
TCP 9345: RKE2 node registration
TCP 6443: Kubernetes API
```

Provide the address using kube-vip across the RKE2 servers or an L4 load
balancer. Include the IP address and DNS name in the RKE2 `tls-san`
configuration.

RKE2 manages separate internal pod and service networks. These ranges do not
need UniFi DHCP scopes:

```text
Node network:    192.168.50.0/24
Pod network:     10.42.0.0/16
Service network: 10.43.0.0/16
```

Verify that the pod and service ranges do not overlap any routed home or VPN
networks before installing RKE2.

## Rancher Management Cluster

Create a second, dedicated single-node RKE2 cluster for Rancher. Do not install
general applications on this cluster; reserve it for Rancher and the supporting
management components.

| Address | Purpose |
| --- | --- |
| `192.168.50.60` | `rancher-mgmt`, RKE2 node, Kubernetes API, and Rancher UI |

The management VM provides:

```text
TCP 6443: Kubernetes API
TCP 80/443: Rancher ingress and UI
```

No RKE2 registration load balancer is required because no additional server or
agent nodes join this management cluster. If the cluster is expanded later,
introduce a fixed registration endpoint before adding nodes.

Use pod and service CIDRs that do not overlap the downstream cluster:

```text
Node network:    192.168.50.0/24
Pod network:     10.52.0.0/16
Service network: 10.53.0.0/16
```

Install Rancher with Helm after the RKE2 node is healthy. Configure:

```text
rancher.lab.steventidd.com A 192.168.50.60
```

The downstream RKE2 cluster nodes must resolve and reach the Rancher URL on TCP
443. Rancher's cluster agents normally initiate this connection from the
downstream cluster to the Rancher management server.

If the Rancher VM is unavailable, existing downstream workloads continue to
run, but the Rancher UI, Fleet reconciliation, and Rancher-driven management
are unavailable until the VM is restored. Back up Rancher and its embedded etcd
data outside the MS-A2 failure domain.

## DNS Plan

The auxiliary VM at `192.168.50.20` will provide DNS for VLAN 50 and forward
non-local queries upstream.

Suggested records include:

```text
harvester.lab.steventidd.com       A 192.168.50.11
dns-harvester.lab.steventidd.com   A 192.168.50.20
jump.lab.steventidd.com            A 192.168.50.21
rke2-api.lab.steventidd.com        A 192.168.50.30
*.apps.lab.steventidd.com          A 192.168.50.50
rancher.lab.steventidd.com         A 192.168.50.60
```

RKE2 CoreDNS remains responsible for Kubernetes service discovery and should
forward non-cluster queries to `192.168.50.20`.

If the Harvester DNS server must resolve names owned by the existing k3s DNS at
`192.168.4.61`, allow only TCP/UDP port 53 from `192.168.50.20` to
`192.168.4.61` and use conditional forwarding for the required zone.

## Firewall Policy

Default to denying unsolicited traffic between VLAN 50 and the existing VLAN
20 Lab network. Add narrow rules for required administration and services.

| Source | Destination | Policy |
| --- | --- | --- |
| Trusted admin devices | Harvester VIP `192.168.50.11` TCP 443 | Allow |
| Trusted admin devices | Jump box `192.168.50.21` TCP 22 | Allow |
| Trusted admin devices | RKE2 API VIP `192.168.50.30` TCP 6443 | Allow |
| Trusted clients | RKE2 ingress VIP `192.168.50.50` TCP 80/443 | Allow as required |
| Trusted admin devices | Rancher VM `192.168.50.60` TCP 443/6443 | Allow |
| Downstream RKE2 nodes | Rancher VM `192.168.50.60` TCP 443 | Allow |
| VLAN 50 | Internet | Allow for updates and image pulls |
| VLAN 50 | VLAN 20 | Deny by default |
| VLAN 20 | VLAN 50 | Deny by default |
| VLAN 50 | VLAN 1 Management | Deny by default |

## Validation Checklist

- [ ] UniFi VLAN 50 gateway is `192.168.50.1/24`.
- [ ] DHCP pool is limited to `192.168.50.100-192.168.50.199`.
- [ ] UniFi-to-Netgear link permits tagged VLAN 50.
- [ ] Netgear port 1 carries tagged VLANs 20 and 50.
- [ ] Netgear port 8 carries tagged VLAN 50 and excludes VLAN 20.
- [ ] Harvester management VLAN ID is `50`.
- [ ] Harvester node IP is `192.168.50.10`.
- [ ] Harvester cluster VIP is `192.168.50.11`.
- [ ] Single-node storage replica count is `1`.
- [ ] `harvester-vlan50` exists and is active in Harvester.
- [ ] A test VM receives an address and reaches `192.168.50.1`.
- [ ] The test VM can resolve DNS and reach the internet.
- [ ] The single Rancher management RKE2 node is healthy.
- [ ] Rancher UI resolves to and is reachable through `192.168.50.60`.
- [ ] The downstream RKE2 cluster successfully registers with Rancher.
- [ ] Trusted admin devices can reach approved Harvester endpoints.
- [ ] VLAN 20 and VLAN 50 are blocked from initiating unwanted cross-VLAN traffic.

## Future Improvements

- Replace the GS308EP with a VLAN-aware 2.5 Gb/s switch.
- Dedicate the second MS-A2 NIC to a custom Harvester VM cluster network.
- Add physical Harvester nodes to provide real compute and storage redundancy.
- Introduce a dedicated storage or backup network if traffic warrants it.
- Back up VM data outside the single MS-A2 failure domain.

## References

- [Harvester hardware and network requirements](https://docs.harvesterhci.io/v1.7/install/requirements/)
- [Harvester ISO installation](https://docs.harvesterhci.io/v1.7/install/index/)
- [Harvester cluster networks](https://docs.harvesterhci.io/v1.7/networking/)
- [Harvester VM networks](https://docs.harvesterhci.io/v1.7/networking/harvester-network/)
- [RKE2 high-availability installation](https://docs.rke2.io/install/ha)
- [Rancher installation requirements](https://ranchermanager.docs.rancher.com/v2.12/getting-started/installation-and-upgrade/installation-requirements)
- [Installing Rancher](https://ranchermanager.docs.rancher.com/getting-started/installation-and-upgrade/)
