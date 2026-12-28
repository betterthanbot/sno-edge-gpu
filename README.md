# sno-edge-gpu

Builds one bootable ISO that installs Single Node OpenShift (SNO) without internet access or an external mirror registry.
The ISO contains OpenShift, all operators and all container images, and the node serves the images from its own registry.

It includes NVIDIA GPU support, local storage, Kafka, PostgreSQL, Redis and NGINX. The ISO is built with the
[openshift-appliance](https://github.com/openshift/appliance) builder.

**Proof of concept, not for production.** Installing erases the server's disks.

![Build with internet, transfer the ISO, install and run without internet](docs/images/overview.svg)

## Table of contents

| Guide | Content |
|---|---|
| [Architecture overview](docs/ARCHITECTURE.md) | Design, timeline, components and status |
| [Quick start](docs/QUICKSTART.md) | Condensed build and install steps |
| [Change and build the ISO](docs/CHANGE-AND-BUILD-ISO.md) | Adding or removing operators, building the ISO |
| [Install guide](docs/INSTALL.md) | Full install: USB, RHEL, AWS or iDRAC virtual DVD |
| [Windows guide](docs/WINDOWS.md) | Installing from a Windows laptop |
| [Many servers](docs/MANY-SERVERS.md) | Installing several servers from one ISO |
| [Using the cluster](docs/USING-THE-CLUSTER.md) | Service addresses, GPU check, DNS, time and debugging |
| [How it works](docs/HOW-IT-WORKS.md) | Reference for every file, setting and build step |
| [Tech debt and known limits](docs/TECH-DEBT.md) | Limitations, certificates, long shutdowns |
