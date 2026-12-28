# Architecture overview

Single Node OpenShift (SNO) installed from one ISO, with no internet connection and no external mirror registry. The ISO
contains the operating system, OpenShift, all operators and all container images. The node serves those images from its
own built-in registry.

![Build with internet, transfer the ISO, install and run without internet](images/overview.svg)

## Requirements

| | Build | Install |
|---|---|---|
| **Internet** | Yes | No |
| **Equipment** | Mac or Linux computer, 150 GB free disk | Server with two empty disks, laptop, network cable |
| **Media** | | 64 GB USB stick, or iDRAC virtual media |
| **Duration** | About 1 hour on fast internet | Plan 1 to 2 hours |

## Installation timeline

![What the server does from power on to ready](images/timeline.svg)

## Offline image pulls

Container images keep their original names, such as `registry.redhat.io/...`. Mirror rules on the node redirect those names
to the built-in registry, which stores its data on the node's own disk. It keeps working after a restart and after the
install media is removed.

![Image pulls are redirected to the registry on the node](images/offline.svg)

## Components

| Component | Role |
|---|---|
| **This repository** | Defines the versions, images, operators and configuration |
| **[openshift-appliance](https://github.com/openshift/appliance)** | Mirrors the content and builds the ISO |
| **Built-in registry** | Serves all images on the node |
| **OpenShift** | Runs the workloads |
| **Operators** | Install and manage the services below |

| Service | Provided by |
|---|---|
| Kafka | Streams for Apache Kafka |
| PostgreSQL | CloudNativePG |
| Redis | Red Hat Redis image, no operator |
| NGINX | NGINX Ingress Operator |
| GPU | Node Feature Discovery and NVIDIA GPU Operator |
| Persistent storage | LVM Storage, on the second disk |

## Status

- **Tested:** installs on AWS without internet, restarts, and an NVIDIA T4.
- **Not tested yet:** physical servers, USB and iDRAC installs, power loss.
- **Updates:** a new version needs a new ISO and a reinstall.
- **Several servers:** possible with one ISO and a small file per server. See [Many servers](MANY-SERVERS.md).
- **Production:** this is a proof of concept. See [Tech debt and known limits](TECH-DEBT.md).

Details of every file and build step: [How it works](HOW-IT-WORKS.md).
