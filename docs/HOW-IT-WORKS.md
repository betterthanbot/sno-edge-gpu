# How it works, in depth

Reference for every file, setting and build step in this repository. For the design, see the
[architecture overview](ARCHITECTURE.md). Terms are in the [glossary](#glossary).

**Contents**

1. [The whole flow](#1-the-whole-flow)
2. [Which file does what](#2-which-file-does-what)
3. [The settings: `site.mk` and `versions/`](#3-the-settings-sitemk-and-versions)
4. [The commands: `Makefile`](#4-the-commands-makefile)
5. [The appliance builder](#5-the-appliance-builder)
6. [ISO content: `appliance-config.yaml`](#6-iso-content-appliance-configyaml)
7. [The cluster's identity: the other templates](#7-the-clusters-identity-the-other-templates)
8. [Embedding the configuration: `customize.sh`](#8-embedding-the-configuration-customizesh)
9. [Installing the operators: `manifests/`](#9-installing-the-operators-manifests)
10. [Configuring the services: `manifests/crs/`](#10-configuring-the-services-manifestscrs)
11. [What happens on the server](#11-what-happens-on-the-server)
12. [Where images come from without internet](#12-where-images-come-from-without-internet)
13. [What is not in Git](#13-what-is-not-in-git)
14. [Glossary](#glossary)

## 1. The whole flow

`make iso` works in two halves:

```mermaid
flowchart TB
    IN["<b>Files you can edit</b><br/>versions: which versions<br/>site.mk: address, name, passwords<br/>templates: ISO content and cluster identity<br/>manifests: operators and services"]
    subgraph A["Half 1: the big generic part. Slow, reused next time"]
        direction LR
        P1["Mirror all<br/>images"] --> P2["Pack them with the<br/>operating system"] --> P3["appliance.iso<br/>38 GB"]
    end
    subgraph B["Half 2: your identity. About 3 minutes"]
        direction LR
        C1["Create password<br/>and certificates"] --> C2["customize.sh puts them<br/>into a copy of the ISO"] --> C3["Final ISO"]
    end
    IN --> A
    A --> B
```

**Why two halves?** The first half is the same for every server and takes long. The second differs per server and is small:
two finished ISOs differed by only 44 KB. That is what makes [many servers from one ISO](MANY-SERVERS.md) possible.

## 2. Which file does what

| File | Purpose |
|---|---|
| `Makefile` | All build commands |
| `site.mk` | **Your settings:** name, addresses, passwords |
| `versions/*.mk` | Which version of OpenShift and of each operator to use |
| `templates/appliance-config.yaml` | **ISO content:** release, operators and extra images |
| `templates/install-config.yaml` | What kind of cluster to make |
| `templates/agent-config.yaml` | Which server leads the installation |
| `templates/static.nmconnection` | The server's fixed network address |
| `customize.sh` | Puts the identity inside the ISO |
| `manifests/*.yaml` | Installs the operators, and Redis |
| `manifests/crs/*.yaml` | Tells each operator what to set up |
| `docs/` | These guides |

**Placeholders** such as `@NODE_IP@` are filled in by `make` from `site.mk` and `versions/`. An unknown
placeholder stops the build.

## 3. The settings: `site.mk` and `versions/`

### `site.mk`

| Line | What it means |
|---|---|
| `CLUSTER_NAME := sno` | The cluster's name. Also the server's host name, and part of the web address |
| `BASE_DOMAIN := edge.lab` | The last part of the web address. Together: `...apps.sno.edge.lab` |
| `NODE_IP := 192.168.50.10` | The server's fixed address |
| `PREFIX := 24` | The network size. 24 is the same as `255.255.255.0` |
| `SUBNET := 192.168.50.0/24` | The whole network the server is in |
| `GATEWAY := 192.168.50.1` | The way out of the network. Must be filled in, but nothing has to answer there |
| `SSH_KEY_FILE` | The public key that may log in to the server later |
| `CORE_PASSWORD` | Password for user `core` at the server's own screen. **Demo only** |
| `REDIS_PASSWORD` | Password for Redis. **Demo only** |

The two passwords and the SSH key are packed into the **first** half. After changing one, run `touch templates/appliance-config.yaml`
before `make iso`. Otherwise the old one is reused.

### `versions/4.22.27.mk`

One file per OpenShift version. `make iso` uses 4.22.27; `make iso V=4.22.26` uses the other file.

| Line | What it means |
|---|---|
| `OCP_VERSION`, `OCP_CHANNEL` | The exact OpenShift version, and the release list it comes from (`stable` or `fast`) |
| `NFD_CHANNEL`, `LVMS_CHANNEL`, `KAFKA_CHANNEL`, `PG_CHANNEL`, `NGINX_CHANNEL`, `GPU_CHANNEL` | The release list for each operator |
| `GPU_VERSION`, `NGINX_VERSION` | One exact version, so that only that one is downloaded |
| `NGINX_IMAGE_TAG` | The NGINX program that belongs to that operator version. Change both together |
| `BUILDER_IMAGE` | The [appliance builder](#5-the-appliance-builder) to use |

## 4. The commands: `Makefile`

`make` skips steps whose output is up to date, so later builds are much faster.

| Command | What it does |
|---|---|
| `make help` | Lists the commands |
| `make versions` | Asks Red Hat's website for the newest versions |
| `make check` | Checks tools, login file, SSH key and free disk space |
| `make vm` | Mac only: starts the small Linux machine the builder runs in |
| `make tools` | Downloads `openshift-install` and `oc` in the right version |
| `make payload` | Half 1: downloads everything and builds the generic ISO |
| `make config` | Creates the cluster's identity: password, certificates, network |
| **`make iso`** | **Runs check, vm, tools, payload and config, then makes the final ISO. This is the only one you need** |
| `make usb DISK=...` | Writes the ISO to a USB stick. Refuses disks that aren't external/USB, and asks first |
| `make hosts` | Prints the line for your laptop's `hosts` file |
| `make status` | Shows how the cluster is doing, from a connected laptop |
| `make clean` | Deletes this version's ISO, passwords **and downloads** |
| `make distclean` | The same for all versions, plus the Mac's build machine |

### The first lines

| Part | What it does |
|---|---|
| `V ?= 4.22.27` | The version used if you don't say otherwise |
| `include versions/$(V).mk`, `include site.mk` | Reads your settings |
| `B`, `ASSETS`, `CFG`, `OUT`, `BIN`, `ISO` | Short names for folders: everything for a version is in `build/<version>/` |
| `ifeq ($(OS),Darwin)` | Differences between Mac and Linux: how to start containers and how to copy big files without using extra space |
| `BUILDER` | The long command that starts the appliance builder in a container. `linux/amd64` means "Intel/AMD version", also on a newer Mac |
| `RENDER` | Fills in the `@PLACEHOLDERS@` |

### `make payload`, step by step

1. Runs `check` and `vm`.
2. Renders `appliance-config.yaml` and all manifests, and puts them in the builder's folder.
3. Writes the list of images to `images.new` and compares it with the last successful build (`images.built`).
4. Runs the builder's `clean`. **If the list changed, or the last build didn't finish, it also deletes the downloads.**
   So after an interrupted build, everything is downloaded again.
5. Runs the builder's `build live-iso`. This is the long part. See [section 5](#5-the-appliance-builder).
6. Remembers the list and deletes temporary files.

### `make config`, step by step

1. Fills in the three identity templates.
2. Creates `99-master-sno-network.yaml`. It tells the **installed** system to keep the same fixed address and name that were
   used during the install.
3. Runs `openshift-install agent create config-image`. This makes the `kubeadmin` password, the certificates, the
   `kubeconfig` file and a very small ISO (57 KB) with the cluster's identity.

### `make iso`, the last steps

1. Copies the generic ISO, so the original stays clean for next time.
2. `iso ignition show` extracts the Ignition config from the ISO.
3. `customize.sh` adds your identity to them. See [section 8](#8-embedding-the-configuration-customizesh).
4. `iso ignition embed` puts them back in.
5. Copies `kubeconfig`, `kubeadmin-password` and `hosts` next to the ISO.

## 5. The appliance builder

[openshift/appliance](https://github.com/openshift/appliance) is an open source project that mirrors an OpenShift release
with its operators and images, and packages the result as a bootable ISO. It runs unmodified as a container, configured
by `appliance-config.yaml`.

A standard disconnected install needs an external mirror registry. The appliance puts that registry **inside the ISO**.

### Build sequence

Taken from a build log.

| # | Step | Command | Result |
|---|---|---|---|
| 1 | Looks up the exact OpenShift release | `oc adm release info` | 191 release images, pinned by digest |
| 2 | Downloads the registry image | `skopeo copy` | Later serves the images **on the node** |
| 3 | Starts a temporary registry on the build computer | `registry serve` | Empty registry |
| 4 | **Mirrors everything in `appliance-config.yaml`** | `oc mirror --v2` | OpenShift, operators and extra images. The longest download |
| 5 | Packs the registry data into one file | `genisoimage` | `data.iso`, 37 GB. Kept for the next build |
| 6 | Extracts the CoreOS ISO from the release | `oc image extract` | CoreOS, 1.5 GB |
| 7 | Extracts the matching installer | `oc adm release extract` | `openshift-install` |
| 8 | Creates an Ignition config without cluster identity | `openshift-install agent create unconfigured-ignition` | Waits for a configuration at boot |
| 9 | Splits the registry data into 3 GB pieces | `split` | 12 pieces |
| 10 | Assembles the ISO and makes it bootable from USB | `isohybrid`, `coreos-installer iso ignition embed` | **`appliance.iso`, 38 GB** |

```mermaid
flowchart LR
    R["Red Hat, NVIDIA,<br/>NGINX, Postgres"] -->|"4. oc mirror"| L["Temporary registry<br/>on the build computer"]
    L -->|"5. pack"| D["data.iso<br/>37 GB"]
    O["OpenShift release"] -->|"6. extract"| C["CoreOS"]
    O -->|"7 and 8. create"| I["Ignition config"]
    D --> X["appliance.iso<br/>38 GB"]
    C --> X
    I --> X
```

### Good to know

- **It checks what it downloads.** Images are identified by digest (`sha256:...`), so altered or corrupted content is rejected.
- **It needs space:** about 113 GB while it is putting things together, because several big copies exist at once.
- **Your Red Hat login is only used for downloading.** We looked inside a finished ISO: the Ignition config contains
  only a dummy login.

### What is inside the finished ISO

| Part | Size | Used for |
|---|---|---|
| CoreOS | 1.5 GB | Live system and installer |
| Registry data (`registry/data.iso*`) | 37 GB | All container images |
| Ignition config | under 1 MB | Install automation and cluster identity |

## 6. ISO content: `appliance-config.yaml`

Anything not listed here is unavailable on the node.

| Setting | What it does | Why it is set like this |
|---|---|---|
| `ocpRelease` | OpenShift version, release list and processor type (`x86_64` is Intel/AMD) | |
| `pullSecret` | Your Red Hat login, for downloading | |
| `sshKey`, `userCorePass` | Who may log in to the server | |
| `enableDefaultSources: false` | Disables the default online catalogs | They can't be reached |
| `useDefaultSourceNames: false` | Gives the mirrored catalogs their own names | With the default names, the marketplace operator deleted one of them |
| `stopLocalRegistry: false` | Keeps the registry running after the install | Images may need to be pulled again later |
| `imageRegistry: useBinary: true` | Runs the build-time registry as a binary, not a container | Nested containers fail under x86 emulation on Apple Silicon |
| `disableSigstoreRegistries` | Skips one kind of signature check for NVIDIA's store | NVIDIA doesn't provide those signatures, and the download would fail |
| `blockedImages` | Images to leave out | GPU drivers and one monitoring program we don't use. Saves about 9 GB |
| `additionalImages` | Images the catalogs don't list | The operators for Postgres and NGINX don't reference the workload image. Redis has no operator |
| `operators` | The operators to pack, per `catalog`, with release list (`channels`) and sometimes one exact version | Only what we need, to keep the ISO small |

## 7. The cluster's identity: the other templates

### `install-config.yaml`: what kind of cluster

| Setting | What it does |
|---|---|
| `metadata.name`, `baseDomain` | Together they form the web address |
| `controlPlane: replicas: 1` | One server that does everything |
| `compute: replicas: 0` | No extra worker servers |
| `networkType: OVNKubernetes` | The standard internal network of OpenShift |
| `machineNetwork` | The network your server is in (`SUBNET`) |
| `platform: none` | Not tied to a cloud or a certain brand of server |
| `pullSecret` | **A dummy, on purpose.** The node only pulls from its own registry, so your real credentials never reach it |
| `sshKey` | Who may log in to the server |

### `agent-config.yaml`: who leads the installation

`rendezvousIP` is the address of the server that runs the installer. With one server, that is the server itself.

### `static.nmconnection`: the fixed address

| Setting | What it does |
|---|---|
| no network card name | Uses the first card with a cable that works. That is why you plug in only **one** |
| `method=manual`, `address1` | Fixed address and gateway. Nothing has to hand out addresses |
| `dns=` the server itself | The server looks up its own names. No separate name server needed |
| `dns-search` | Lets short names work |
| `ipv6: disabled` | Only the older, more common kind of address is used |

## 8. Embedding the configuration: `customize.sh`

The appliance normally expects a second, small config ISO at install time. This script embeds it, so a single ISO is
enough. It adds four items to the Ignition config:

| Added | What it does |
|---|---|
| `sno-static.nmconnection` | Static network profile for the live system |
| `/etc/hostname` | The server's name |
| `/etc/assisted/agentconfig.iso` | The small identity ISO, as a file |
| `sno-config.service` | Attaches that file as a loop device at boot (`losetup`) |

A udev rule in the installer reacts to the label `agent_configimage`, loads the configuration and starts the install.

`jq` replaces existing entries with the same path, so the script can run more than once on the same config.

## 9. Installing the operators: `manifests/`

Almost every file has the same three blocks:

| Block | Purpose |
|---|---|
| `Namespace` | Isolates the service |
| `OperatorGroup` | Sets which namespaces the operator watches |
| `Subscription` | Installs an operator: `name`, `channel` and catalog (`source`). `Automatic` needs no manual approval |

`source: cs-redhat-operator-index-v4-22` and `cs-certified-operator-index-v4-22` are the mirrored catalogs on the node.

| File | Installs | Anything special |
|---|---|---|
| `nfd.yaml` | Node Feature Discovery | Finds out what hardware is in the server |
| `gpu-operator.yaml` | NVIDIA GPU Operator | |
| `lvms.yaml` | LVM Storage | The `privileged` labels let it work with real disks |
| `kafka.yaml` | Streams for Apache Kafka (`amq-streams`) | |
| `postgres.yaml` | CloudNativePG | |
| `nginx.yaml` | NGINX Ingress Operator | Also has a `SecurityContextConstraints`: the exact, small set of rights NGINX gets |
| `nvidia-k8s-mirror.yaml` | Nothing: it is a mirror rule | Without it, two NVIDIA images can't be pulled offline and the GPU stays unavailable |
| `redis.yaml` | Redis itself, without an operator | See below |

`openshift.io/cluster-monitoring: "true"` on some namespaces enables OpenShift monitoring there.

**`redis.yaml`** has four blocks: a `Namespace`, a `Secret` (the password), a `Service` (a fixed internal name and
port 6379) and a `StatefulSet` (runs one Redis and keeps its data). In the last one:

- `image: ...@sha256:...` is the exact image from the ISO
- `readinessProbe` runs `redis-cli ping` before the pod receives traffic
- `resources` reserves a little processor time and memory
- `volumeClaimTemplates` asks for 10 GB on the data disk

## 10. Configuring the services: `manifests/crs/`

Custom resources that configure the installed operators, applied in numerical order.

| File | Creates | Key settings |
|---|---|---|
| `10-nfd` | Hardware detection | `deviceClassWhitelist`: look for network cards (`0200`), graphics cards (`03`) and accelerators (`12`). Checks every 60 seconds |
| `20-clusterpolicy` | GPU driver and device plugin | See below |
| `30-lvmcluster` | Volume group and storage class `lvms-vg1` | `Static`: only disks present at install time. `sizePercent: 90`: keep 10% spare. `overprovisionRatio: 10`: may promise 10 times the real space |
| `40-nginx` | NGINX ingress controller | Ports `30080` and `30443`, because OpenShift itself uses 80 and 443 |
| `50-kafka-nodepool` | One Kafka node with 20 GB | `roles: [controller, broker]`: it does both jobs. `deleteClaim: false`: keep the data if Kafka is removed |
| `51-kafka` | Kafka cluster | Port 9092 is plain, 9093 is encrypted. All the `1`s mean one copy of the data, because there is one server. `entityOperator` manages topics and users |
| `60-postgres` | One PostgreSQL instance with 20 GB | `imageName` must be exactly the image listed in `appliance-config.yaml` |

**`20-clusterpolicy` in detail:**

| Setting | What it does |
|---|---|
| `driver`, `use_ocp_driver_toolkit` | Builds the NVIDIA driver for exactly this system. That is why the GPU is ready later than the rest |
| `toolkit`, `cdi` | Lets containers use the card |
| `devicePlugin` | Advertises the GPU as `nvidia.com/gpu` |
| `gfd` | Labels the node with GPU model and memory |
| `dcgmExporter`, `nodeStatusExporter` | Measurements such as temperature and load |
| `dcgm`, `migManager`, `sandboxWorkloads` | Off: not needed here |
| `wait-for-namespace` | Helps the server's waiting script, see [section 11](#11-what-happens-on-the-server) |

**Requirement:** each file must have exactly **one** line with `namespace:`. The server's script reads it to know which
operator to wait for. No such line: the file is skipped. Two: it waits forever.

## 11. What happens on the server

Times were measured on AWS. USB or virtual media is slower.

```mermaid
sequenceDiagram
    participant U as You
    participant S as Install media
    participant M as Server (memory)
    participant D as Server (own disk)
    U->>S: Boot the server from the ISO
    S->>M: 0 min: CoreOS starts in memory
    M->>M: Finds its identity, starts the registry
    M->>M: 3 min: checks the hardware, starts the install
    M->>D: Writes CoreOS and the registry data to disk
    M->>D: 17 min: restarts from its own disk
    D->>D: 24 to 35 min: operators install from the registry
    D->>D: 36 min: settings are applied, services start
    D->>U: 41 min: ready, you can log in
```

### Phase 1: running from the ISO

| What starts | What it does |
|---|---|
| `sno-config.service` | Attaches the embedded config ISO |
| `load-config-iso` | Loads the configuration and checks that it matches the release |
| `start-local-registry` | Starts the registry with the data on the ISO |
| `assisted-service`, `agent` | The installer, and the agent that inspects the hardware |
| `start-cluster-installation` | Starts the install once validation passes |
| `bootkube` | Runs the temporary bootstrap control plane |

Then CoreOS is written to the disk, and the server restarts.

**Which disk?** The installer chooses, and with several disks you can't be sure which. That is why every disk you want to keep must
be unplugged.

### Phase 2: running from its own disk

| What starts | What it does |
|---|---|
| `start-local-registry` | The same registry, now from the disk (`/var/lib/iri-registry`, which the server shows as 35G) |
| OpenShift | Brings up its 34 cluster operators |
| The `Subscription`s | OpenShift installs the operators from section 9 |
| `apply-operator-crs` | For each file from section 10, in order: wait until that operator is ready, then apply the file. It checks once a minute and keeps trying |

The install media is no longer needed. After every restart, phase 2 simply runs again and skips what is already there.

### Certificates

The server's first certificates last about a day and renew by themselves while it runs. That is why it must stay on for the
first 24 hours. See [Tech debt](TECH-DEBT.md#certificates-and-switching-the-server-off).

## 12. Where images come from without internet

1. A pod requests an image, for example `registry.redhat.io/rhel9/redis-7`.
2. Mirror rules (`ImageDigestMirrorSet`, `ImageTagMirrorSet`) say: for `registry.redhat.io/rhel9`, ask
   `registry.appliance.openshift.com:22625/rhel9` instead.
3. `/etc/hosts` on the node resolves that name to `127.0.0.1`, the node itself.
4. The built-in registry serves the image.

`oc mirror` writes these rules during the build. **The most specific rule wins.** The generated rule
for `nvcr.io/nvidia/k8s` covers tags but not digests; `nvidia-k8s-mirror.yaml` adds the missing one.

**Are images ever deleted?** Not from the built-in registry. Cached copies can be removed when the disk is almost full, and
are then pulled again. See [Tech debt](TECH-DEBT.md#are-the-images-from-the-iso-ever-deleted).

## 13. What is not in Git

These are left out on purpose (`.gitignore`):

| Not in Git | Why |
|---|---|
| `pull-secret.json` | Your personal Red Hat login. **Never share it** |
| `build/` | The ISO, the downloads, and the cluster's passwords and keys |
| `bin/` | Downloaded tools. `make` fetches them again |

Everything needed to build and install **is** in Git. Anyone with their own Red Hat login can make their own ISO.

## Glossary

| Term | Meaning |
|---|---|
| **Catalog** | Index of available operators and their versions |
| **CR (custom resource)** | Configuration object for an operator |
| **CSV** | ClusterServiceVersion: the installed version of an operator and its status |
| **Disconnected** | Without internet access |
| **Ignition** | First-boot configuration for CoreOS |
| **LVMS** | LVM Storage: local persistent volumes on the node's disks |
| **Mirror** | Local copy of a remote registry's content |
| **NFD** | Node Feature Discovery: labels nodes with their hardware features |
| **Pull secret** | Credentials for Red Hat's registries |
| **PVC** | PersistentVolumeClaim: a request for storage |
| **SNO** | Single Node OpenShift |
