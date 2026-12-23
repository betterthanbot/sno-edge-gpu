# sno-edge-gpu

Builds **one bootable ISO** on an internet-connected laptop that installs a fully disconnected
Single Node OpenShift with NFD and the NVIDIA GPU Operator. Demo/POC only.

It uses Red Hat's [openshift-appliance](https://github.com/openshift/appliance) builder: every image
goes on the ISO, and the node runs its own registry. No DHCP, DNS or internet is needed at the edge.

## Build (laptop)

Needs `podman`, `jq`, ~150 GiB free disk, and your
[pull secret](https://console.redhat.com/openshift/install/pull-secret) saved as `./pull-secret.json`.

```sh
make iso                      # default version
make iso V=4.22.26            # another one from versions/
make usb DISK=/dev/diskN      # erases the stick; or copy build/<V>/out to the edge PC and dd it there
```

The first run mirrors tens of GB. Later runs reuse `build/<V>/appliance/appliance.iso`, so changing
`site.mk` only takes seconds. Every `make iso` makes a **new cluster identity**: keep the
`build/<V>/out` folder (ISO, kubeconfig, kubeadmin-password, hosts) together.

## Install (edge machine)

1. BIOS: UEFI boot, Secure Boot **off** (the NVIDIA module is unsigned), clock set to the correct **UTC** time.
2. Plug **one** network cable into anything with link (switch or your laptop). It can be isolated, but a
   port with no link gets no IP and the install will not start.
3. Boot the ISO. **This erases the target disk.** With several disks, unplug the ones you want to keep.
4. Leave the USB in until `make status` shows the GPU. After the reboot the machine must start
   from its internal disk, not the USB.

Minimum: 8 cores, 16 GB RAM, 120 GB SSD. 32 GB and 250 GB+ is more comfortable (the images stay on disk).

## Use it

Give your laptop an address in the node's subnet (e.g. `192.168.50.20/24`), append
`build/<V>/out/hosts` to `/etc/hosts`, then:

```sh
make status
```

Console: <https://console-openshift-console.apps.sno.edge.lab> (`kubeadmin` + `out/kubeadmin-password`).
SSH: `ssh core@192.168.50.10`. After OpenShift is up, allow 10-20 minutes for the GPU driver to compile.

GPU check:

```sh
oc -n nvidia-gpu-operator exec ds/nvidia-driver-daemonset -c nvidia-driver-ctr -- nvidia-smi
```

(The daemonset name has an OS suffix; see `oc -n nvidia-gpu-operator get ds`.)

## DNS and time

- **DNS:** the node runs dnsmasq and resolves `api`, `api-int` and `*.apps` to its own IP. Laptops use
  the `/etc/hosts` line above; each extra app route needs its own entry there.
- **Time:** there is no NTP server, so the node runs on its hardware clock. Set the BIOS clock (UTC) before
  installing: certificates are generated on the build laptop and fail if the node's clock is behind it.

## Files

| Path | What |
|---|---|
| `versions/*.mk` | One file per version set. Copy one to add a version; `make versions` shows what is current |
| `site.mk` | IP, cluster name, domain, SSH key, `core` password |
| `templates/` | Appliance, install and network config (`@VARS@` filled in by make) |
| `manifests/` | Operator subscriptions; `manifests/crs/` is applied once the operators are ready |
| `customize.sh` | Puts the network and cluster config inside the ISO |

## Debugging an install

On the node console (user `core`, password in `site.mk`):

```sh
journalctl -fu sno-config -u 'load-config-iso@*' -u start-local-registry -u assisted-service   # booted from ISO
sudo journalctl -fu apply-operator-crs                                                         # after install
```
