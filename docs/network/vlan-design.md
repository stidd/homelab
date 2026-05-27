# Homelab VLAN Design

This document describes the UniFi Dream Router 7 VLAN layout for the homelab
network.

## VLANs

| VLAN | Name | Subnet | Purpose |
| --- | --- | --- | --- |
| 1 | Management | `192.168.1.0/24` | Native management network for router, switch, APs, and current UniFi management |
| 10 | Trusted | `192.168.10.0/24` | Family phones, laptops, desktops, tablets |
| 20 | Lab | `192.168.4.0/24` | k3s nodes, homelab services, lab DNS, ingress VIPs |
| 30 | IoT | `192.168.30.0/24` | Smart TVs, speakers, home assistants, appliance devices |
| 40 | Security | `192.168.40.0/24` | Planned security cameras and camera-adjacent devices |

VLAN 99 / `192.168.99.0/24` was considered for management, but the current
implemented design keeps management on UniFi's native VLAN 1.

## Current Lab Reservations

The Lab VLAN keeps the existing `192.168.4.0/24` subnet so the k3s cluster can
move behind VLAN isolation without changing node IPs, kube-vip, Istio, Rancher,
Fleet, Longhorn, or split DNS.

| Address | Purpose |
| --- | --- |
| `192.168.4.46` | `hp1` k3s node |
| `192.168.4.47` | `hp2` k3s node |
| `192.168.4.48` | `hp3` k3s node |
| `192.168.4.50` | Kubernetes API VIP |
| `192.168.4.60` | Istio ingress VIP |
| `192.168.4.61` | Homelab LAN DNS VIP |

## Logical Topology

```mermaid
flowchart TD
    Internet((Internet))
    UDR[UniFi Dream Router 7]
    Switch[Managed Switch]
    AP[UniFi Access Point]

    Internet --> UDR
    UDR -->|802.1Q trunk| Switch
    Switch -->|802.1Q trunk| AP

    subgraph MGMT["VLAN 1 Management - 192.168.1.0/24"]
        MGMTGW[Gateway 192.168.1.1]
        UDRMgmt[UDR Management IP]
        SwitchMgmt[Netgear switch management IP]
        APMgmt[AP Management IP]
    end

    subgraph TRUSTED["VLAN 10 Trusted - 192.168.10.0/24"]
        TRUSTEDGW[Gateway 192.168.10.1]
        TrustedClients[Family phones, laptops, desktops]
    end

    subgraph LAB["VLAN 20 Lab - 192.168.4.0/24"]
        LABGW[Gateway 192.168.4.1]
        HP1[hp1 - 192.168.4.46]
        HP2[hp2 - 192.168.4.47]
        HP3[hp3 - 192.168.4.48]
        APIVIP[Kubernetes API VIP - 192.168.4.50]
        IstioVIP[Istio Ingress VIP - 192.168.4.60]
        DNSVIP[Homelab DNS VIP - 192.168.4.61]
    end

    subgraph IOT["VLAN 30 IoT - 192.168.30.0/24"]
        IOTGW[Gateway 192.168.30.1]
        IoTDevices[Smart TVs, assistants, appliance devices]
    end

    subgraph SECURITY["VLAN 40 Security - 192.168.40.0/24 - planned"]
        SECURITYGW[Gateway 192.168.40.1]
        Cameras[Security cameras]
    end

    Switch -->|access VLAN 20| HP1
    Switch -->|access VLAN 20| HP2
    Switch -->|access VLAN 20| HP3

    AP -->|SSID: Trusted| TrustedClients
    AP -->|SSID: IoT| IoTDevices
    AP -->|SSID: Security, if wireless cameras exist| Cameras

    UDR -.-> MGMTGW
    UDR -.-> TRUSTEDGW
    UDR -.-> LABGW
    UDR -.-> IOTGW
    UDR -.-> SECURITYGW
```

## Physical Switching Notes

The Netgear GS308EP is a third-party managed switch, so UniFi sees it as a
client device rather than an adopted UniFi switch. UniFi topology may show
downstream HP nodes as connected directly to the Dream Router 7 uplink port even
though they are physically attached to the Netgear switch.

Dream Router 7 port 3 is the uplink to the Netgear switch and should behave as a
trunk:

```text
Native / untagged: VLAN 1 Management
Tagged: VLAN 10 Trusted
Tagged: VLAN 20 Lab
Tagged: VLAN 30 IoT
Tagged: VLAN 40 Security, when added
```

Netgear uplink port should match:

```text
PVID / untagged: VLAN 1 Management
Tagged: VLAN 10 Trusted
Tagged: VLAN 20 Lab
Tagged: VLAN 30 IoT
Tagged: VLAN 40 Security, when added
```

Netgear HP node ports should be Lab access ports:

```text
PVID / untagged: VLAN 20 Lab
Tagged: none, unless a node intentionally needs trunking
```

## kube-vip and UniFi Client Visibility

kube-vip advertises VIPs with ARP from whichever node currently owns the VIP.
UniFi tracks MAC addresses and may display a node under a VIP address instead of
the node's own IP.

Example:

```text
hp2 node IP:      192.168.4.47
hp2 MAC:          10:e7:c6:0d:73:42
Homelab DNS VIP: 192.168.4.61
```

If hp2 is currently advertising `192.168.4.61`, UniFi may show the MAC
`10:e7:c6:0d:73:42` as `192.168.4.61` rather than `192.168.4.47`. This is
expected and does not indicate the node is missing.

## Lab Service Flow

```mermaid
flowchart LR
    Client[Trusted client]
    DNS[Homelab DNS<br/>192.168.4.61]
    Istio[Istio ingress VIP<br/>192.168.4.60]
    Rancher[Rancher<br/>rancher.steventidd.com]
    Longhorn[Longhorn<br/>longhorn.steventidd.com]
    Apps[Future apps<br/>*.steventidd.com]

    Client -->|DNS query for *.steventidd.com| DNS
    DNS -->|A record: 192.168.4.60| Client
    Client -->|HTTPS| Istio
    Istio --> Rancher
    Istio --> Longhorn
    Istio --> Apps
```

## Suggested Firewall Policy

Default stance:

- Allow established and related traffic.
- Allow each VLAN to reach the internet unless intentionally restricted.
- Deny unsolicited traffic between VLANs.
- Add explicit allow rules for needed cross-VLAN access.

| Source | Destination | Policy | Notes |
| --- | --- | --- | --- |
| Trusted | Lab DNS `192.168.4.61` | Allow TCP/UDP 53 | For `*.steventidd.com` resolution |
| Trusted | Istio VIP `192.168.4.60` | Allow TCP 80/443 | Access Rancher, Longhorn, and apps |
| Trusted admin devices | Kubernetes API VIP `192.168.4.50` | Allow TCP 6443 | Admin-only kubeconfig access |
| Trusted admin devices | Management VLAN | Allow admin ports | UniFi/router/switch/AP management |
| Lab | Internet | Allow | Image pulls, updates, GitHub, Helm repos |
| Lab | Management | Deny by default | Add narrow exceptions only if needed |
| IoT | Internet | Allow or restrict | Depends on device needs |
| IoT | Trusted | Deny | Prevent IoT initiating access to trusted devices |
| IoT | Lab | Deny by default | Add explicit exceptions for Home Assistant if needed |
| Security | Internet | Deny or restrict | Prefer no direct camera internet access |
| Security | Trusted | Deny | Cameras should not initiate to trusted clients |
| Security | Lab | Allow only to NVR/Home Assistant if needed | Narrow destination/ports |
| Management | All VLANs | Allow admin access | Only from trusted admin devices if possible |

## Wireless Mapping

Recommended SSID mapping:

| SSID | VLAN | Notes |
| --- | --- | --- |
| Trusted Wi-Fi | 10 | Phones, laptops, tablets |
| IoT Wi-Fi | 30 | Smart home devices |
| Security Wi-Fi | 40 | Only if cameras/security devices are wireless |

Management devices such as the UDR, switches, and APs currently live in native
VLAN 1. They do not need a public SSID.

## Migration Notes

1. Keep UniFi infrastructure on native VLAN 1 Management.
2. Use Dream Router 7 port 3 as the trunk to the Netgear switch.
3. Create VLAN 20 Lab using `192.168.4.0/24`.
4. Move `hp1`, `hp2`, and `hp3` Netgear switch ports to access VLAN 20.
5. Preserve the existing Lab reservations:
   - `192.168.4.46-48` for nodes
   - `192.168.4.50` for Kubernetes API
   - `192.168.4.60` for Istio
   - `192.168.4.61` for homelab DNS
6. Validate k3s:
   - `kubectl get nodes`
   - `kubectl get pods -A`
   - `curl -k https://rancher.steventidd.com`
   - `curl -k https://longhorn.steventidd.com`
7. Create Trusted, IoT, and Security VLANs after the Lab VLAN is stable.

## Open Decisions

- Whether cameras are wired, wireless, or mixed.
- Whether Home Assistant will live in Lab, IoT, or on a dedicated host.
- Which Trusted devices are allowed to administer Kubernetes and management
  interfaces.
- Whether homelab DNS should remain client-side split DNS only, or later be
  distributed by DHCP.
- Whether to keep management permanently on native VLAN 1 or later migrate to a
  dedicated VLAN 99.
