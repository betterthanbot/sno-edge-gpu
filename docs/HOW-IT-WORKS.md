# How it works, in depth

This explains every file and command in this project, in plain words. New here? Read [the big picture](ARCHITECTURE.md) first.
Unknown word? See the [word list](#word-list) at the end.

**Contents**

1. [The whole flow](#1-the-whole-flow)
2. [Which file does what](#2-which-file-does-what)
3. [The settings: `site.mk` and `versions/`](#3-the-settings-sitemk-and-versions)
4. [The commands: `Makefile`](#4-the-commands-makefile)
5. [The appliance builder](#5-the-appliance-builder)
6. [The packing list: `appliance-config.yaml`](#6-the-packing-list-appliance-configyaml)
7. [The cluster's identity: the other templates](#7-the-clusters-identity-the-other-templates)
8. [One stick instead of two: `customize.sh`](#8-one-stick-instead-of-two-customizesh)
9. [Installing the operators: `manifests/`](#9-installing-the-operators-manifests)
10. [Configuring the services: `manifests/crs/`](#10-configuring-the-services-manifestscrs)
11. [What happens on the server](#11-what-happens-on-the-server)
12. [Where images come from without internet](#12-where-images-come-from-without-internet)
13. [What is not in Git](#13-what-is-not-in-git)
14. [Word list](#word-list)

## 1. The whole flow

You run one command, `make iso`. It works in two halves:

```mermaid
flowchart TB
    IN["<b>Files you can edit</b><br/>versions: which versions<br/>site.mk: address, name, passwords<br/>templates: packing list and identity<br/>manifests: operators and services"]
    subgraph A["Half 1: the big generic part. Slow, reused next time"]
        direction LR
        P1["Download all<br/>programs"] --> P2["Pack them with the<br/>operating system"] --> P3["appliance.iso<br/>38 GB"]
    end
    subgraph B["Half 2: your identity. About 3 minutes"]
        direction LR
        C1["Create password<br/>and certificates"] --> C2["customize.sh puts them<br/>into a copy of the ISO"] --> C3["Final ISO, ready<br/>for the stick"]
    end
    IN --> A
    A --> B
```

**Why two halves?** The first half is the same for every server and takes long. The second is different per server but tiny:
two finished ISOs differed by only 44 KB. That is what makes [many servers from one ISO](MANY-SERVERS.md) possible.

## 2. Which file does what

| File | In one sentence |
|---|---|
| `Makefile` | The recipe book: every `make ...` command is defined here |
| `site.mk` | **Your settings:** name, addresses, passwords |
| `versions/*.mk` | Which version of OpenShift and of each operator to use |
| `templates/appliance-config.yaml` | **The packing list:** every program that goes on the ISO |
| `templates/install-config.yaml` | What kind of cluster to make |
| `templates/agent-config.yaml` | Which server leads the installation |
| `templates/static.nmconnection` | The server's fixed network address |
| `customize.sh` | Puts the identity inside the ISO |
| `manifests/*.yaml` | Installs the operators, and Redis |
| `manifests/crs/*.yaml` | Tells each operator what to set up |
| `docs/` | These guides |

**Words between `@` signs,** such as `@NODE_IP@`, are blanks. `make` fills them in from `site.mk` and `versions/`. If a
blank has a name that `make` doesn't know, the build stops instead of making a broken ISO.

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

`make` runs recipes. It also skips work that is already done, which is why a second build is much faster.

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
| `RENDER` | Fills in the `@BLANKS@` |

### `make payload`, step by step

1. Runs `check` and `vm`.
2. Fills in the packing list and all manifests, and puts them in the builder's folder.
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
2. `iso ignition show` takes the start-up instructions out of the ISO.
3. `customize.sh` adds your identity to them. See [section 8](#8-one-stick-instead-of-two-customizesh).
4. `iso ignition embed` puts them back in.
5. Copies `kubeconfig`, `kubeadmin-password` and `hosts` next to the ISO.

## 5. The appliance builder

**In one sentence:** a packing machine that downloads a complete OpenShift with all its parts and turns it into one file a
server can start from.

It is an open source project in the OpenShift organisation: [openshift/appliance](https://github.com/openshift/appliance).
We don't change it. We only give it a packing list, and it runs as a container.

**Why do we need it?** The normal way to install without internet needs a second server, a "mirror registry", that holds
all the software. The builder puts that registry **inside the ISO**, so there is no second server.

### What it does, in order

This comes from the log of a real build.

| # | What happens | The command behind it | Result |
|---|---|---|---|
| 1 | Looks up the exact OpenShift release | `oc adm release info` | A fixed list of 191 OpenShift programs, each with a fingerprint |
| 2 | Downloads a small registry program | `skopeo copy` | This will later serve the software **on the server** |
| 3 | Starts a temporary registry on the build computer | `registry serve` | An empty library, ready to fill |
| 4 | **Fills it with everything on the packing list** | `oc mirror --v2` | OpenShift, operators and extra images. The longest download |
| 5 | Packs that library into one file | `genisoimage` | `data.iso`, 37 GB. Kept for the next build |
| 6 | Takes the server's operating system out of the release | `oc image extract` | CoreOS, 1.5 GB |
| 7 | Takes out the matching installer | `oc adm release extract` | `openshift-install` |
| 8 | Creates start-up instructions without an identity | `openshift-install agent create unconfigured-ignition` | "Wait for a configuration, then install" |
| 9 | Cuts the library into 3 GB pieces | `split` | 12 pieces |
| 10 | Puts system, library and instructions together, and makes it start from USB | `isohybrid`, `coreos-installer iso ignition embed` | **`appliance.iso`, 38 GB** |

```mermaid
flowchart LR
    R["Red Hat, NVIDIA,<br/>NGINX, Postgres"] -->|"4. oc mirror"| L["Temporary library<br/>on the build computer"]
    L -->|"5. pack"| D["data.iso<br/>37 GB"]
    O["OpenShift release"] -->|"6. take out"| C["CoreOS<br/>operating system"]
    O -->|"7 and 8. create"| I["Start-up<br/>instructions"]
    D --> X["appliance.iso<br/>38 GB"]
    C --> X
    I --> X
```

### Good to know

- **It checks what it downloads.** Images are identified by a fingerprint (`sha256:...`), so a changed or damaged one is refused.
- **It needs space:** about 113 GB while it is putting things together, because several big copies exist at once.
- **Your Red Hat login is only used for downloading.** We looked inside a finished ISO: the start-up instructions contain
  only a dummy login.

### What is inside the finished ISO

| Part | Size | Used for |
|---|---|---|
| CoreOS | 1.5 GB | The system the server starts from |
| The library (`registry/data.iso*`) | 37 GB | Every program the server will ever need |
| Start-up instructions ("ignition") | under 1 MB | What to do after starting, plus your identity |

## 6. The packing list: `appliance-config.yaml`

If something isn't on this list, the server doesn't have it and can't get it.

| Setting | What it does | Why it is set like this |
|---|---|---|
| `ocpRelease` | OpenShift version, release list and processor type (`x86_64` is Intel/AMD) | |
| `pullSecret` | Your Red Hat login, for downloading | |
| `sshKey`, `userCorePass` | Who may log in to the server | |
| `enableDefaultSources: false` | Turns off OpenShift's own online app stores | They can't be reached |
| `useDefaultSourceNames: false` | Gives our app stores their own names | With the standard names, OpenShift once deleted ours |
| `stopLocalRegistry: false` | Keeps the library running after the install | It is needed again after every clean-up or restart of a service |
| `imageRegistry: useBinary: true` | Runs the temporary library as a normal program, not a container | A container inside a container doesn't work on newer Macs |
| `disableSigstoreRegistries` | Skips one kind of signature check for NVIDIA's store | NVIDIA doesn't provide those signatures, and the download would fail |
| `blockedImages` | Things **not** to pack | GPU drivers and one monitoring program we don't use. Saves about 9 GB |
| `additionalImages` | Extra programs to pack | The operators for Postgres and NGINX don't list the actual program. Redis has no operator |
| `operators` | The operators to pack, per app store (`catalog`), with release list (`channels`) and sometimes one exact version | Only what we need, to keep the ISO small |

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
| `pullSecret` | **A dummy, on purpose.** The server only uses its own library, so your real login never gets there |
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

## 8. One stick instead of two: `customize.sh`

**The problem:** the builder normally expects **two** things: the big generic ISO, and a second small one with the identity.

**The trick:** this script hides the small one inside the big one. It adds four things to the start-up instructions:

| Added | What it does |
|---|---|
| `sno-static.nmconnection` | The fixed address, active from the first second |
| `/etc/hostname` | The server's name |
| `/etc/assisted/agentconfig.iso` | The small identity ISO, as a file |
| `sno-config.service` | At start-up, presents that file as if it were a second USB stick (`losetup`) |

The installer already watches for a disk with the label `agent_configimage`. It sees our "stick", reads the identity, and
starts by itself.

**The lines:** `set -euo pipefail` stops at the first error. `b64` turns files into text so they fit in the instructions. `jq`
edits the instructions: it removes older versions of the same files, then adds ours.

## 9. Installing the operators: `manifests/`

Almost every file has the same three blocks:

| Block | Think of it as | What it does |
|---|---|---|
| `Namespace` | A room | Keeps the service separate from the others |
| `OperatorGroup` | The caretaker's work area | Says which room the operator looks after |
| `Subscription` | An order form | "Install this operator (`name`), from this release list (`channel`), out of this app store (`source`)." `Automatic` means: no approval needed |

`source: cs-redhat-operator-index-v4-22` and `cs-certified-operator-index-v4-22` are **our** app stores on the server.

| File | Installs | Anything special |
|---|---|---|
| `nfd.yaml` | Node Feature Discovery | Finds out what hardware is in the server |
| `gpu-operator.yaml` | NVIDIA GPU Operator | |
| `lvms.yaml` | LVM Storage | The `privileged` labels let it work with real disks |
| `kafka.yaml` | Streams for Apache Kafka (`amq-streams`) | |
| `postgres.yaml` | CloudNativePG | |
| `nginx.yaml` | NGINX Ingress Operator | Also has a `SecurityContextConstraints`: the exact, small set of rights NGINX gets |
| `nvidia-k8s-mirror.yaml` | Nothing. It is a redirect rule | Without it two NVIDIA programs were looked for on the internet, and the GPU didn't work |
| `redis.yaml` | Redis itself, without an operator | See below |

`openshift.io/cluster-monitoring: "true"` on some rooms lets OpenShift's monitoring collect measurements there.

**`redis.yaml`** has four blocks: a `Namespace` (room), a `Secret` (the password), a `Service` (a fixed internal name and
port 6379) and a `StatefulSet` (runs one Redis and keeps its data). In the last one:

- `image: ...@sha256:...` is the exact program from the ISO
- `readinessProbe` asks Redis "are you there?" (`ping`) before sending it work
- `resources` reserves a little processor time and memory
- `volumeClaimTemplates` asks for 10 GB on the data disk

## 10. Configuring the services: `manifests/crs/`

An operator that is installed still does nothing. These files tell it what to set up. The numbers set the order.

| File | What it asks for | The important lines |
|---|---|---|
| `10-nfd` | "Look at the hardware" | `deviceClassWhitelist`: look for network cards (`0200`), graphics cards (`03`) and accelerators (`12`). Checks every 60 seconds |
| `20-clusterpolicy` | "Make the NVIDIA card usable" | See below |
| `30-lvmcluster` | "Use the empty disks for storage" | `Static`: only disks present at install time. `sizePercent: 90`: keep 10% spare. `overprovisionRatio: 10`: may promise 10 times the real space |
| `40-nginx` | "Start NGINX" | Ports `30080` and `30443`, because OpenShift itself uses 80 and 443 |
| `50-kafka-nodepool` | "One Kafka server with 20 GB" | `roles: [controller, broker]`: it does both jobs. `deleteClaim: false`: keep the data if Kafka is removed |
| `51-kafka` | "Start Kafka" | Port 9092 is plain, 9093 is encrypted. All the `1`s mean one copy of the data, because there is one server. `entityOperator` manages topics and users |
| `60-postgres` | "One Postgres with 20 GB" | `imageName` must be exactly the image on the packing list |

**`20-clusterpolicy` in detail:**

| Setting | What it does |
|---|---|
| `driver`, `use_ocp_driver_toolkit` | Builds the NVIDIA driver for exactly this system. That is why the GPU is ready later than the rest |
| `toolkit`, `cdi` | Lets containers use the card |
| `devicePlugin` | Tells OpenShift "this server has a GPU", so applications can ask for one |
| `gfd` | Writes down the card's model and memory |
| `dcgmExporter`, `nodeStatusExporter` | Measurements such as temperature and load |
| `dcgm`, `migManager`, `sandboxWorkloads` | Off: not needed here |
| `wait-for-namespace` | Helps the server's waiting script, see [section 11](#11-what-happens-on-the-server) |

**The strict rule:** each file must have exactly **one** line with `namespace:`. The server's script reads it to know which
operator to wait for. No such line: the file is skipped. Two: it waits forever.

## 11. What happens on the server

Times are from our cloud test. A USB stick is slower.

```mermaid
sequenceDiagram
    participant U as You
    participant S as USB stick
    participant M as Server (memory)
    participant D as Server (own disk)
    U->>S: Start the server from the stick
    S->>M: 0 min: CoreOS starts in memory
    M->>M: Finds its identity, starts the library
    M->>M: 3 min: checks the hardware, starts the install
    M->>D: Writes the system and the library to disk
    M->>D: 17 min: restarts from its own disk
    D->>D: 24 to 35 min: operators install from the library
    D->>D: 36 min: settings are applied, services start
    D->>U: 41 min: ready, you can log in
```

### Phase 1: running from the stick

| What starts | What it does |
|---|---|
| `sno-config.service` | Ours: shows the hidden identity ISO to the installer |
| `load-config-iso` | Reads the identity and checks it belongs to this OpenShift version |
| `start-local-registry` | Starts the library, straight from the stick |
| `assisted-service`, `agent` | The installer, and its helper that inspects the hardware |
| `start-cluster-installation` | Waits until all checks pass, then presses "install" |
| `bootkube` | Runs a temporary OpenShift in memory, which prepares the real one |

Then CoreOS is written to the disk, and the server restarts.

**Which disk?** The installer chooses, and with several disks you can't be sure which. That is why every disk you want to keep must
be unplugged.

### Phase 2: running from its own disk

| What starts | What it does |
|---|---|
| `start-local-registry` | The same library, now from the disk (`/var/lib/iri-registry`, which the server shows as 35G) |
| OpenShift | Starts its 34 parts one after another |
| The `Subscription`s | OpenShift installs the operators from section 9 |
| `apply-operator-crs` | For each file from section 10, in order: wait until that operator is ready, then apply the file. It checks once a minute and keeps trying |

From now on the stick isn't needed. After every restart, phase 2 simply runs again and skips what is already there.

### Certificates

The server's first certificates last about a day and renew by themselves while it runs. That is why it must stay on for the
first 24 hours. See [Tech debt](TECH-DEBT.md#certificates-and-switching-the-server-off).

## 12. Where images come from without internet

An **image** is a packed program. Its name says where it comes from, for example `registry.redhat.io/rhel9/redis-7`.

1. OpenShift wants to start a program and reads its name.
2. Redirect rules (`ImageDigestMirrorSet`, `ImageTagMirrorSet`) say: for `registry.redhat.io/rhel9`, ask
   `registry.appliance.openshift.com:22625/rhel9` instead.
3. That name looks like a website, but `/etc/hosts` on the server says it is `127.0.0.1`: **the server itself**.
4. The library hands over the program, and it starts.

`oc mirror` writes these rules during the build. **The most exact rule wins.** That caused our NVIDIA problem: an exact rule for
`nvcr.io/nvidia/k8s` only worked for names with a version, not for fingerprints. Our extra file adds the missing one.

**Are images ever deleted?** The library never is. Working copies can be when the disk is almost full, and are then loaded
from the library again. See [Tech debt](TECH-DEBT.md#are-the-images-from-the-iso-ever-deleted).

## 13. What is not in Git

These are left out on purpose (`.gitignore`):

| Not in Git | Why |
|---|---|
| `pull-secret.json` | Your personal Red Hat login. **Never share it** |
| `build/` | The ISO, the downloads, and the cluster's passwords and keys |
| `bin/` | Downloaded tools. `make` fetches them again |

Everything needed to build and install **is** in Git. Anyone with their own Red Hat login can make their own ISO.

## Word list

| Word | Meaning |
|---|---|
| **Appliance builder** | The tool that packs everything into one ISO |
| **Catalog** | An app store for operators |
| **Certificate** | A digital ID card, so computers know who they are talking to |
| **Cluster** | One OpenShift installation. Here it is a single server |
| **Container** | A program running in its own closed box |
| **CoreOS** | The operating system OpenShift runs on |
| **CR (custom resource)** | A settings file for an operator |
| **Disconnected** | Without internet |
| **Ignition** | Instructions the server follows the first time it starts |
| **Image** | A packed program, ready to run as a container |
| **ISO** | One file with everything needed to start a computer from a stick |
| **kubeconfig** | A key file that gives full control of the cluster |
| **Manifest** | A text file (YAML) that says what should exist |
| **Mirror** | A local copy of something that is normally online |
| **Namespace** | A separate room for one service |
| **Node** | A server in a cluster |
| **OpenShift** | Red Hat's platform for running and watching containers |
| **Operator** | A helper program that installs and looks after one service |
| **Pull secret** | Your login for Red Hat's downloads |
| **PVC** | A request for storage space |
| **Registry** | A library of images |
| **SNO** | Single Node OpenShift: OpenShift on one server |
