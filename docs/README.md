# OpenShift on one server, without internet

Single Node OpenShift with GPU support, storage, Kafka, Postgres, Redis and Nginx, installed from one ISO. No internet and
no separate mirror registry needed. **Proof of concept, not for production.**

![Build with internet, transfer the ISO, install and run without internet](images/overview.svg)

| Guide | Content |
|---|---|
| [Architecture overview](ARCHITECTURE.md) | Design, timeline, components and status |
| [Quick start](QUICKSTART.md) | Condensed build and install steps |
| [Install guide](INSTALL.md) | Full install: USB, RHEL, AWS or iDRAC virtual DVD |
| [Windows guide](WINDOWS.md) | Installing from a Windows laptop |
| [Many servers](MANY-SERVERS.md) | Installing several servers from one ISO |
| [Change and build the ISO](CHANGE-AND-BUILD-ISO.md) | Adding or removing operators, building the ISO |
| [Using the cluster](USING-THE-CLUSTER.md) | Service addresses, GPU check, DNS, time and debugging |
| [How it works](HOW-IT-WORKS.md) | Reference for every file, setting and build step |
| [Tech debt and known limits](TECH-DEBT.md) | Limitations, certificates, long shutdowns |
