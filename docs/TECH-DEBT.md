# Tech debt and known limits

This is a **proof of concept**. It shows that OpenShift can be installed from one ISO, without internet and
without a separate mirror registry. It is **not** ready for production. This page lists what we knowingly left out.

*Certificate dates and cluster state were read from a test cluster on AWS, one day old, on 27 December 2026.
Items marked (untested) come from documentation or experience and were not tried on this setup.*

## The five that will hurt first

1. **Switching the server off can lock it out**, from about one day after a new install, or about 30 days later on.
   It is recoverable. [See below](#certificates-and-switching-the-server-off).
2. **There is no simple upgrade or security patching.** Every change means building and carrying in new media.
3. **There are no backups.** Data that is deleted or damaged can't be brought back.
4. **The clock drifts.** There is no time server, and certificates depend on the clock.
5. **Anything not on the ISO can't be used.** That includes any new app, version or operator.

## Certificates, and switching the server off

**Do the certificates expire after 30 days?** Some do. OpenShift renews them by itself, but **only while the server is
running**. If it is off when they expire, nobody renews them.

| Certificate | Valid for | Renewed by itself while running? |
|---|---|---|
| The node's own (kubelet), **first one after install** | **About 1 day** | Yes, then about 30 days each time |
| The node's own (kubelet), later ones | About 30 days | Yes |
| Several inside the control plane | About 30 days | Yes |
| Signer behind the node certificates (`kube-apiserver-to-kubelet-signer`) | 1 year | Yes |
| Postgres | 90 days | Yes, by its operator |
| Kafka | 1 year | Yes, by its operator |
| Web pages (router) | 2 years | **Not checked. Plan to renew by hand.** |
| Database (etcd) | 5 years | Not checked |
| Admin login in the `kubeconfig` file | 10 years | No |

**If the server is off for more than 30 days, is it gone?** No, but it probably won't come back **by itself**:

| Off for | What to expect |
|---|---|
| Past the end of the first day of a new install | The node certificate has expired. Needs the recovery below. |
| Less than about 30 days, after the first day | Normally starts by itself, if the current certificate is still valid |
| More than about 30 days | Node stays `NotReady` and apps don't start until you do the recovery below |
| More than 1 year after the install | Red Hat doesn't expect a clean restart. Plan to reinstall. |

The clock starts at the last renewal, not when you switch off, so "30 days" can be less in practice.
(untested: we restarted this cluster after minutes, never after weeks.)

### Before you switch it off

Leave a new server **running for its first 24 hours or more**. Then check how long you have, on the server:

```sh
sudo openssl x509 -noout -enddate -in /var/lib/kubelet/pki/kubelet-client-current.pem
```

Switch it on again before that date and leave it running for a few hours. The final deadline, about 1 year:

```sh
oc -n openshift-kube-apiserver-operator get secret kube-apiserver-to-kubelet-signer \
  -o jsonpath='{.metadata.annotations.auth\.openshift\.io/certificate-not-after}{"\n"}'
```

### Recovery after a long time off (untested here)

This follows Red Hat's documented way: approve the node's requests for new certificates.

1. **Set the clock first**, in the BIOS, to the correct UTC time. A wrong clock makes valid certificates look expired.
2. Start the server and wait 15 minutes. Log in with `ssh core@192.168.50.10`, which doesn't depend on OpenShift. You
   need the SSH key from the ISO build. Without it, use a keyboard and screen, and the `core` password from `site.mk`.
3. Use the server's own admin login:

   ```sh
   sudo -i
   export KUBECONFIG=/etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/localhost.kubeconfig
   oc get nodes
   ```

   If that gives a certificate error, use `localhost-recovery.kubeconfig` from the same folder.
4. Look at the waiting requests, and approve them. Only approve requests from this server (`system:node:sno` and
   `node-bootstrapper`):

   ```sh
   oc get csr
   oc get csr -o name | xargs oc adm certificate approve
   ```

5. **Do step 4 again after a few minutes.** A second round appears once the first is approved.
6. Wait until `oc get nodes` says `Ready` and `oc get co` is healthy.

**To fix this debt:** keep the server on, or start it every 2 to 3 weeks. For servers that stay in storage, test this
recovery on purpose and automate it.

### Is the ISO itself limited in time?

We found no expiry date on the ISO's built-in tokens. Installing from an ISO that is months old is untested. The
server's clock must never be **earlier** than the moment the ISO was built.

## Day 2: running it after the install

| Debt | What it means | How to fix it later |
|---|---|---|
| **OpenShift upgrades** | No update service. The ISO tool can build an upgrade ISO, but its authors call that **experimental**, and that ISO must stay attached afterwards. Not tried here. | Test the upgrade ISO, use a real mirror registry, or reinstall per version |
| **Operator upgrades** | New versions need a new catalog and new images on the server. No process exists. | Same as above |
| **Security fixes** | Images are frozen on build day and grow old. Nobody is told about new problems. | Rebuild regularly, and scan the images |
| **Adding an app or operator** | Its images aren't on the server. The supported way here is a new ISO **and a full reinstall**. | A mirror registry, or a tested way to load images from USB |
| **Changing the IP or name** | Built in at install time. | Reinstall with a new ISO |
| **Alerts go nowhere** | Problems only show in the console. No email or chat is set up. | Connect Alertmanager to something on the local network |
| **Permanent alerts** | "Clock not synchronising" (critical) and "cannot retrieve updates" are always on, so real alerts are easy to miss. | Add a time server, and silence the rest |
| **Monitoring history is lost** | Metrics are kept in temporary storage. | Give monitoring a volume |
| **No central logs** | Logs stay on the server and get overwritten. | Add a logging operator to the ISO |
| **No image registry for users** | OpenShift's internal registry is off, so building images on the cluster doesn't work. | Give it a volume and switch it on |
| **Remote support is hard** | No internet means no telemetry and no remote help. | Agree how to get diagnostic files off site |

## Data and storage

| Debt | What it means |
|---|---|
| **No backups** | None for the cluster (etcd), Postgres, Kafka or Redis. RAID protects against a broken disk, **not** against deleting something by mistake. |
| **Storage is overbooked** | Local storage may promise up to 10 times the space that exists. A full disk can stop every service at once. |
| **Storage is tied to the disk's hardware ID** | If the data disk is moved to another machine or RAID card, its ID can change and the server ignores it. Kafka, Postgres and Redis then hang at `ContainerCreating`. The data is still there. We hit this when changing the AWS machine type, and fixed it by registering the disk again with `lvmdevices --adddev`. A normal restart doesn't change the ID. |

## Are the images from the ISO ever deleted?

**Not the copy that matters.** The server keeps every image twice on its own disk:

| Copy | Where | Size here | Deleted automatically? |
|---|---|---|---|
| **The baked images** (built-in registry) | `/var/lib/iri-registry` | 35 GB | **No.** OpenShift doesn't manage this folder. |
| The working copy | `/var/lib/containers` | 21 GB | **Sometimes**, see below |

- **Disk getting full:** when the disk is more than **85%** full, OpenShift deletes working copies that no container is
  using, oldest use first, until it is back to 80%.
- **Old or "stale" images:** never deleted because of their age. That feature is off (`imageMaximumGCAge: 0s`).
- **After a deletion:** the next time the image is needed, the server loads it again from the baked copy. No internet or
  ISO needed. We checked all 103 images on a test server with the ISO removed: every one could be loaded again.

**What can still go wrong**

- Images that did **not** come from the ISO, for example loaded by hand from a USB stick, have no baked copy. Once deleted,
  they are gone. Put them on the ISO instead.
- If the disk stays full, OpenShift also starts stopping apps. Deleting images won't help enough, because the baked copy
  stays.
- Never delete `/var/lib/iri-registry` to free up space.

**Can it be changed?** Yes, but it is rarely worth it. Using a 250 GB or bigger disk for OpenShift is the simpler fix.
The limits are set with a `KubeletConfig` (`imageGCHighThresholdPercent` and `imageGCLowThresholdPercent`), and a
`PinnedImageSet` protects chosen images from deletion. Applying them can restart the server. (untested here)

Check the disk on the server with `df -h /var`.

## Clock and names

- **No time server.** The server trusts its own hardware clock, which drifts. This also adds **about 3 minutes to every
  start**. Fix: a small local time server, such as a GPS clock or the customer's own.
- **No real DNS.** Each laptop needs lines in its `hosts` file, one for every app address. Fix: records in the site's DNS.

## Security

| Debt | What it means |
|---|---|
| **Demo passwords in git** | The `core` and Redis passwords are in `site.mk`, and also inside the ISO. |
| **The ISO and `out` folder are secrets** | Whoever has them can control the cluster. They aren't encrypted. |
| **One shared admin** | Everyone uses `kubeadmin`. No personal accounts, so no record of who did what. |
| **Kafka is open inside the cluster** | Port 9092 has no password and no encryption. |
| **Browser warnings** | The web certificates are self-signed, which teaches people to click warnings away. |
| **Secure Boot is off** | The NVIDIA driver built here isn't signed. |
| **Disks aren't encrypted** | A stolen server or disk can be read. |
| **No hardening** | No network rules between apps, no compliance scan. |

## The build itself

| Debt | What it means |
|---|---|
| **The disk choice isn't fixed** | The installer decides which disk gets OpenShift. In both of our two-disk tests it took the smaller one, but don't rely on that. Fix: set a disk rule with the real server's details. |
| **Builds aren't repeatable** | Most operators follow a channel, so the same files can give newer versions next month. Fix: pin every version. |
| **Pinned images go stale** | GPU, Postgres, Redis and Nginx images are written in by hand and must be updated together with their operators. |
| **Hand-made workarounds** | `nvidia-k8s-mirror.yaml` and the custom catalog names work around tool behaviour. Check them again with every new version. |
| **No automatic tests** | A forgotten image only shows up as a failed install. |
| **Everything is rebuilt for any image change** | About 45 minutes and tens of GB. |
| **`4.22.26` was never tested** | Only `4.22.27` was. |
| **Nginx operator is on an `alpha` channel** | It is the only channel its vendor offers. |

## Not proven yet

- [ ] A real baremetal server or workstation: RAID, network cards, boot order
- [ ] Two GPUs in one server
- [ ] A network without DHCP. AWS also hands out the address, so the ISO's fixed address isn't fully proven.
- [ ] Any upgrade
- [ ] Any backup and restore
- [ ] Starting after more than 30 days off

## Check before real use: support and licences

- Is a cluster built with the `openshift-appliance` tool from `quay.io/edge-infrastructure` supported by Red Hat?
- Subscriptions: OpenShift, and Streams for Apache Kafka.
- Vendor support for NVIDIA, CloudNativePG and the F5 Nginx operator, if you need someone to call.
