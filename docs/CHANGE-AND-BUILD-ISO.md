# Change the operators and build the ISO

Use this to **add or remove operators** and make a new ISO. To install the ISO, see [INSTALL.md](INSTALL.md).

The server has no internet, so **everything it will ever need must be on the ISO**. If you forget something, it
can't be downloaded later.

## 1. Get the build computer ready

- Linux on an Intel/AMD computer (tested on RHEL 9), or a Mac. It needs **internet** and **150 GB** of free disk.
- Install the tools. On RHEL or Fedora: `sudo dnf install -y podman jq make perl curl git`
- Get this repository, and open a terminal in its folder.
- Download your pull secret from <https://console.redhat.com/openshift/install/pull-secret> and save it in this
  folder as `pull-secret.json`.
- You need an SSH key. If `~/.ssh/id_rsa.pub` doesn't exist, run `ssh-keygen -t rsa`. Only this key can log in to
  the server later.

## 2. Check the IP addresses

An IP address is like a house number for a computer. Every computer needs a **different** one.

| Who | Address | Where it comes from |
|---|---|---|
| The server | `192.168.50.10` | `NODE_IP` in `site.mk`. **It is baked into the ISO.** |
| Your laptop | `192.168.50.20` | You type it in yourself (after the install) |
| Network size (subnet) | `192.168.50.0/24`, also written `255.255.255.0` | `SUBNET` and `PREFIX` in `site.mk` |
| Gateway | `192.168.50.1` | `GATEWAY` in `site.mk`. Nothing has to answer there. |

**Which addresses should I use?**

- **Only the laptop is plugged into the server:** use the ones above. Change nothing.
- **The server joins an office network:** ask the network team these three questions, and build the ISO
  with their answers (below):
  1. "Can I have one free, fixed IP address for a server?" → `NODE_IP`
  2. "What is the subnet?" (looks like `10.1.2.0/24`) → `SUBNET`, and the number after `/` is `PREFIX`
  3. "What is the gateway?" → `GATEWAY`

**Which address is inside my ISO?** Open the file called `hosts` that sits next to the ISO. The number at
the start of the line is the server's address:

```sh
cat hosts
```

**What is my laptop's address right now?**

| Laptop | Type this | Look for |
|---|---|---|
| Linux | `ip -br addr` | the line of your network cable |
| Mac | `ifconfig \| grep "inet "` | a line with `192.168.50.` |
| Windows | `ipconfig` | "IPv4 Address" under Ethernet |

**Is the server's address free?** Before the server is switched on, run `ping 192.168.50.10`. **No** answer is
good. If something answers, another machine already uses that address: pick a different one.

**Is the server there?** After the install has started, run the same `ping`. Now it **should** answer.

**What address does the server think it has?** On the server itself (user `core`): `ip -br addr`.

**To change the addresses,** edit these lines in `site.mk` before you build. All four must fit together:

```make
NODE_IP      := 192.168.50.10
PREFIX       := 24
SUBNET       := 192.168.50.0/24
GATEWAY      := 192.168.50.1
```

You can't change the address of a finished cluster. A new address means a new ISO and a new install.

## 3. What is on the ISO now

| What | Operator to install | Settings (`manifests/crs/`) | Needs |
|---|---|---|---|
| GPU | `manifests/nfd.yaml`, `gpu-operator.yaml`, `nvidia-k8s-mirror.yaml` | `10-nfd`, `20-clusterpolicy` | |
| Storage | `manifests/lvms.yaml` | `30-lvmcluster` | a second, empty disk |
| Nginx | `manifests/nginx.yaml` | `40-nginx` | an extra image |
| Kafka | `manifests/kafka.yaml` | `50-kafka-nodepool`, `51-kafka` | storage |
| Postgres | `manifests/postgres.yaml` | `60-postgres` | storage, an extra image |
| Redis | `manifests/redis.yaml` (plain image, no operator) | | storage, an extra image |

The list of things to **download** is in `templates/appliance-config.yaml`.

## 4. Remove an operator

Example: Kafka.

1. Delete its files:

   ```sh
   rm manifests/kafka.yaml manifests/crs/50-kafka-nodepool.yaml manifests/crs/51-kafka.yaml
   ```

2. In `templates/appliance-config.yaml`, delete its lines under `operators:`

   ```yaml
      - name: amq-streams
        channels:
          - name: @KAFKA_CHANNEL@
   ```

3. If it has an image under `additionalImages:` in the same file, delete that line too.

Don't remove storage while Kafka, Postgres or Redis are still there: they need it.

## 5. Add an operator

Example: the Local Storage operator.

**a. Find its name, catalog and channel.** Look it up on <https://catalog.redhat.com>, then check it exists for this
OpenShift version. Change the name after `package==`:

```sh
curl -s 'https://catalog.redhat.com/api/containers/v1/operators/bundles?filter=package==local-storage-operator;ocp_version==4.22;latest_in_channel==true' \
  | jq -r '.data[] | [.package, .source_index_container_path, .channel_name, .version_original, (if .is_default_channel then "DEFAULT" else "" end)] | @tsv'
```

Use the channel marked `DEFAULT`. No output means it isn't available for this version.

**b. Download it.** In `templates/appliance-config.yaml`, add it under the matching catalog
(`redhat-operator-index` or `certified-operator-index`). Keep the spaces exactly like the lines around it:

```yaml
      - name: local-storage-operator
        channels:
          - name: stable
```

**c. Install it.** Create `manifests/local-storage.yaml`:

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-local-storage
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: openshift-local-storage
  namespace: openshift-local-storage
spec:
  targetNamespaces:
    - openshift-local-storage
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: local-storage-operator
  namespace: openshift-local-storage
spec:
  name: local-storage-operator
  channel: stable
  source: cs-redhat-operator-index-v@OCP_MINOR_DASHED@
  sourceNamespace: openshift-marketplace
  installPlanApproval: Automatic
```

For the certified catalog, use `cs-certified-operator-index-v@OCP_MINOR_DASHED@` as the `source`. Some operators can
only watch all namespaces. If the operator's page says so, delete the two `targetNamespaces` lines and write `spec: {}`.

**d. Give it settings (only if it needs them).** Put them in `manifests/crs/`, for example `70-myapp.yaml`. They are
applied in number order once the operator is ready. Two strict rules, or the install waits forever:

- one object per file, with exactly **one** `namespace:` line
- the namespace must be the one the operator is installed in

**e. Add images the operator doesn't bring along.** This is the most common mistake. Many operators don't list the
actual program (Postgres and Nginx didn't). Look in the operator's documentation for the image it starts, and add it
under `additionalImages:` in `templates/appliance-config.yaml`:

```yaml
additionalImages:
  - name: quay.io/example/myapp@sha256:...
```

Your own apps' images go here too. Use the exact same image name and version in your settings file.

## 6. Check, then build

Every line must start with `1`:

```sh
for f in manifests/crs/*.yaml; do echo "$(grep -c 'namespace:' $f) $f"; done
```

Build it. This downloads a lot and took about 45 minutes on a fast connection:

```sh
sudo make iso SSH_KEY_FILE=$HOME/.ssh/id_rsa.pub     # Linux
make iso                                             # Mac
```

Then check that the server will find every image:

```sh
cd build/4.22.27/appliance/cache/4.22.27-x86_64/cluster-resources
for k in idms itms; do sudo cat $k-oc-mirror.yaml | awk '/source:/{print $NF}' | sort -u > /tmp/$k; done
comm -13 /tmp/idms /tmp/itms; cd -
```

It should print only `docker.io/nginx` and `nvcr.io/nvidia/k8s`; both are already handled. If it prints **anything
else**, images from there may not be found on the server. Copy `manifests/nvidia-k8s-mirror.yaml` to a new file, change
its `name`, `source` and `mirrors` to match, and build again.

## 7. Take the result

Everything is in `build/4.22.27/out/`. Keep the 4 files together:

| File | What it is |
|---|---|
| `sno-4.22.27.iso` | The installer |
| `hosts` | The server's address and names |
| `kubeconfig` | The key for the `oc` command |
| `kubeadmin-password` | The password for the web page |

- **Every build makes a new cluster with a new password.** Old files don't work with a new ISO.
- **Keep the folder private.** Anyone who has it controls the server.
- Write it to a USB stick with `sudo make usb DISK=/dev/sdX` (on a Mac `make usb DISK=/dev/diskN`). **This erases the stick.**

## 8. Start the server from the ISO

The ISO is a complete installer. You do **not** need to install RHEL or anything else first.
Pick the one that matches you.

### A. A normal server (easiest)

1. Plug the USB stick into the server.
2. Switch the server on and press the **boot menu** key again and again (often **F11** or **F12**; the start screen usually shows it).
3. Choose the USB stick from the list. Choose the one that says **UEFI** if there are two.

Use this one-time menu instead of changing the boot order for good. After the install, the server must start
from its own disk, not from the USB stick.

### B. The server is already running RHEL

RHEL is only used to start the USB stick. **The install can erase RHEL and everything on that disk.**

1. Copy the ISO to the RHEL machine and plug in an empty USB stick (64 GB).
2. Find the stick's name. It is the one with `usb` in the TRAN column, for example `sdb`:

   ```sh
   lsblk -o NAME,SIZE,TRAN,MODEL
   ```

3. Write the ISO to the stick. **This erases the stick. The wrong name erases the wrong disk.**

   ```sh
   sudo dd if=sno-4.22.27.iso of=/dev/sdX bs=4M status=progress conv=fsync
   ```

4. Reboot, press the boot menu key, and choose the stick (same as A). If you can't reach the keyboard, tell
   the server to use the stick for the next start only:

   ```sh
   sudo efibootmgr                      # find the USB line, for example Boot0003
   sudo efibootmgr --bootnext 0003
   sudo reboot
   ```

You can't write the ISO onto the disk RHEL is running from. If you use a second internal disk instead of a
USB stick, it must be **smaller than 100 GB**. The installer may otherwise choose it as the place to install
OpenShift, and fail.

### C. A cloud machine (AWS EC2)

A cloud machine has no USB port, so you give it the ISO as a disk.

1. From any running Linux machine in the same zone, attach a new **60 GB** disk and write the ISO to it with the
   `dd` command from B. Then detach it.
   The disk must be bigger than the ISO but **smaller than 100 GB**.
2. Create the machine for OpenShift with any Linux image. Its private IP must be the server address from the
   table above. Choose a type with at least 8 CPUs and 32 GB RAM, UEFI boot, and **no built-in temporary
   disk** (`m6i.2xlarge` works).
3. **Stop** it. Detach its disk. Then attach, in this order:

   | Disk | Attach as |
   |---|---|
   | The ISO disk | `/dev/xvda` (the boot disk; use the machine's own root device name) |
   | A blank disk, 250 GB | `/dev/sdf` |
   | A second blank disk, 200 GB | `/dev/sdg` |

   ```sh
   aws ec2 stop-instances   --instance-ids <machine>
   aws ec2 detach-volume    --volume-id <its old disk>
   aws ec2 attach-volume    --volume-id <ISO disk>   --instance-id <machine> --device /dev/xvda
   aws ec2 attach-volume    --volume-id <blank 250>  --instance-id <machine> --device /dev/sdf
   aws ec2 attach-volume    --volume-id <blank 200>  --instance-id <machine> --device /dev/sdg
   aws ec2 start-instances  --instance-ids <machine>
   ```

4. It installs and restarts from its new disk by itself. In our tests nothing had to be swapped.
5. Before you remove the ISO disk later, stop the machine and attach the disk that holds OpenShift as
   `/dev/xvda`. AWS won't start a machine without a boot disk.

## 9. Test it before you trust it

Install the new ISO on a test machine first. When it is done, connect your laptop as in
[INSTALL.md](INSTALL.md), step 7, and run this in the repository folder:

```sh
export KUBECONFIG=$PWD/build/4.22.27/out/kubeconfig
OC=$PWD/bin/4.22.27/oc                  # built with sudo? use: OC="sudo -E $PWD/bin/4.22.27/oc"
$OC get co                              # AVAILABLE should be True everywhere
$OC get csv -A                          # every operator should say Succeeded
$OC get pvc -A                          # every volume should say Bound
$OC get pods -A | grep -vE 'Running|Completed'
```

| What you see | What it means |
|---|---|
| `ImagePullBackOff` | An image isn't on the ISO. Run `$OC describe pod <name> -n <namespace>`, find its name, and add it (step 5e). |
| An operator is missing from `get csv` | Wrong name, channel or `source`. Run `$OC get sub -A -o yaml` and read the message. |
| A volume stays `Pending` | There is no second empty disk. |
| Old `installer-...` pods with `Error` | Left over from the install. Ignore them if `get co` looks good. |
