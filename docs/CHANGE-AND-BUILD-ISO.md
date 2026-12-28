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

The server's address is fixed in the ISO. The defaults suit a direct cable between laptop and server. To join an existing
network, get a free address, the subnet and the gateway from the network team. More detail:
[IP addresses in the install guide](INSTALL.md#2-check-the-ip-addresses).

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

See [step 5 of the install guide](INSTALL.md#5-start-the-server-from-the-iso): USB stick, existing RHEL, AWS, or iDRAC virtual DVD.

## 9. Verify the new ISO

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
