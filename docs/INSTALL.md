# Install OpenShift on a server

Installs Single Node OpenShift from the ISO, **without internet**. Plan 1 to 2 hours, mostly unattended.

> **Warning: this erases the server.** Unplug every disk you want to keep.

**Windows laptop?** Use the [Windows guide](WINDOWS.md). **More than one server?** Read [Many servers](MANY-SERVERS.md) first.

*Tested on AWS, including with one NVIDIA T4 card. Not yet tested on a baremetal server or workstation.*

## 1. Requirements

- [ ] The **server**: at least 8 CPU cores and 32 GB of memory
- [ ] **Two empty disks** in it, 250 GB or bigger: one for OpenShift, one for your data
      (with a RAID card, make two RAID volumes)
- [ ] A **64 GB USB stick**, or iDRAC with virtual media ([5D](#d-remote-idrac-virtual-dvd))
- [ ] A **laptop** and **one network cable**
- [ ] The **`out` folder** from whoever built the ISO. It has 4 files that belong together:
      `sno-4.22.27.iso`, `hosts`, `kubeconfig`, `kubeadmin-password`

No `out` folder yet? Build it first: [CHANGE-AND-BUILD-ISO.md](CHANGE-AND-BUILD-ISO.md).

## 2. Check the IP addresses

| Who | Address | Where it comes from |
|---|---|---|
| The server | `192.168.50.10` | `NODE_IP` in `site.mk`. **It is baked into the ISO.** |
| Your laptop | `192.168.50.20` | You type it in yourself (step 7) |
| Network size (subnet) | `192.168.50.0/24`, also written `255.255.255.0` | `SUBNET` and `PREFIX` in `site.mk` |
| Gateway | `192.168.50.1` | `GATEWAY` in `site.mk`. Nothing has to answer there. |

**Which addresses should I use?**

- **Only the laptop is plugged into the server:** use the ones above. Change nothing.
- **The server joins an office network:** ask the network team these three questions, and build the ISO
  with their answers (see [the build guide](CHANGE-AND-BUILD-ISO.md)):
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

## 3. Put the ISO on the USB stick

Write the ISO as a raw image; copying the file isn't enough. **This erases the stick.**
Installing through iDRAC? Skip this step.

- **Windows:** open [Rufus](https://rufus.ie), choose the stick and the ISO, press Start, and pick **DD Image** mode.
- **Linux:** find the stick with `lsblk -o NAME,SIZE,TRAN,MODEL` (it says `usb`), then:

  ```sh
  sudo dd if=sno-4.22.27.iso of=/dev/sdX bs=4M status=progress conv=fsync
  ```

- **Mac:** find the stick with `diskutil list external`, then:

  ```sh
  diskutil unmountDisk /dev/diskN
  sudo dd if=sno-4.22.27.iso of=/dev/rdiskN bs=4m
  ```

## 4. Get the server ready

1. Plug **one** network cable from the server to the laptop. Don't use a port marked management.
2. Switch the server on and open its settings (often **F2** or **Del**; the start screen usually shows it). Set:
   - Boot mode: **UEFI**
   - Secure Boot: **Off**
   - Clock: the correct time in **UTC** (search the web for "UTC time now")
3. If it has a RAID card, create the two volumes now.
4. Save and restart.

## 5. Start the server from the ISO

No operating system is needed on the server beforehand. Choose one:

- [A. USB stick](#a-usb-stick)
- [B. The server is already running RHEL](#b-the-server-is-already-running-rhel)
- [C. A cloud machine (AWS EC2)](#c-a-cloud-machine-aws-ec2)
- [D. Remote: iDRAC virtual DVD](#d-remote-idrac-virtual-dvd)

### A. USB stick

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

### D. Remote: iDRAC virtual DVD

iDRAC presents the ISO on your laptop to the server as a DVD drive, so no USB stick is needed. *Not tested yet: have a
USB stick as a fallback.*

**Requirements**

- iDRAC license **Enterprise** or higher
- Network connections from the server for **both** the iDRAC port and **one** normal network port. Without a link on the
  normal port the install doesn't start. A small switch can connect both to the laptop
- An address on the laptop in the iDRAC network, plus `192.168.50.20` for OpenShift. Alternatively, set iDRAC to a free
  address in the same network, for example `192.168.50.5`
- *OS to iDRAC Pass-through* switched **off** in the iDRAC settings. It can appear as an extra network card and take the
  server's IP address

**Steps**

1. Finish [step 4](#4-get-the-server-ready): UEFI on, Secure Boot off, clock in UTC.
2. Open `https://<iDRAC address>` in a browser, log in, and start the **Virtual Console**.
3. Select **Virtual Media > Connect Virtual Media**.
4. Under **Map CD/DVD**, choose `sno-4.22.27.iso` and select **Map Device**.
5. Select **Boot > Virtual CD/DVD/ISO** and confirm. This applies to the next start only.
6. Select **Power > Reset System** (or **Power On System**).
7. Follow the install in the Virtual Console. Keep the laptop awake and the console window open until the cluster is
   healthy: the server reads from the laptop throughout.
8. Select **Virtual Media > Disconnect Virtual Media**.

Menu names differ slightly between iDRAC versions.

| Problem | Solution |
|---|---|
| The installer starts again after the restart | Disconnect the virtual DVD and boot from the internal disk |
| The server starts an older ISO | iDRAC kept the previous session. Restart iDRAC and map the ISO again |
| The install is very slow | The ISO is 38 GB: at 100 Mbit/s, one full read takes about 50 minutes. Use a 1 Gbit/s wired connection, or a USB stick |

## 6. Wait

The install is unattended and takes 1 to 2 hours, including one restart. Keep the install media connected and the server
powered on. Errors and timeouts on the screen are expected during this time.

## 7. Connect your laptop

Use a **static IP address** on the laptop: there is no DHCP on a direct connection. If the server is on an office network,
request a second fixed address for the laptop.

1. Turn off Wi-Fi. Give the cable connection a fixed address:
   - **Windows:** Settings > Network > Ethernet > IP assignment > Edit > Manual > IPv4
   - **Mac:** System Settings > Network > Ethernet > Details > TCP/IP > Manually
   - **Linux:** Settings > Network > Wired > IPv4 > Manual

   IP address `192.168.50.20`, subnet mask `255.255.255.0`, leave the gateway empty.
   (Different network? Use the addresses from step 2.)

2. Check that the server answers: `ping 192.168.50.10`

3. Add the server's names to the laptop's hosts file. In the `out` folder:
   - **Mac or Linux:** `sudo sh -c 'cat hosts >> /etc/hosts'`
   - **Windows:** open Notepad **as administrator**, open `C:\Windows\System32\drivers\etc\hosts`, and paste the line
     from the `hosts` file at the bottom. Save.

## 8. Open OpenShift

1. In your browser, go to <https://console-openshift-console.apps.sno.edge.lab>
2. The browser warns you about the certificate. That is expected: choose **Advanced**, then **Proceed**.
   It may ask twice.
3. User name: `kubeadmin`. Password: the text inside the file `kubeadmin-password`.

When the overview page reports the cluster as healthy, remove the USB stick or disconnect the virtual DVD.

> **Leave the server on for at least 24 hours.** Its first certificates last only about a day and renew by themselves
> while it runs. Going to switch it off for weeks? Read [this first](TECH-DEBT.md#certificates-and-switching-the-server-off).

## 9. Prove it works without internet

Optional. Verifies that the server is offline and that all images came from the ISO.

In the OpenShift page, go to **Compute > Nodes**, click **sno**, then **Terminal**. Paste this first:

```sh
chroot /host
export KUBECONFIG=/etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/localhost.kubeconfig
```

**Check 1: can the server reach the internet?**

```sh
for u in https://google.com https://quay.io https://registry.redhat.io https://nvcr.io; do
  curl -s -m 5 -o /dev/null $u && echo "$u REACHED" || echo "$u blocked"
done
```

Every line must say `blocked`.

**Check 2: does it have a login for Red Hat or NVIDIA downloads?**

```sh
oc get secret pull-secret -n openshift-config -o jsonpath='{.data.\.dockerconfigjson}' | base64 -d | jq -c '.auths|keys'
```

It must say `[""]`. That means there is no real login, so it couldn't download Red Hat's protected software even with internet.

**Check 3: where does it get its software?**

```sh
oc get imagedigestmirrorset -o jsonpath='{range .items[*].spec.imageDigestMirrors[*]}{.mirrors[0]}{"\n"}{end}' | cut -d/ -f1 | sort -u
grep appliance /etc/hosts
du -shL /var/lib/iri-registry
```

- The first line must be `registry.appliance.openshift.com:22625`, and nothing else.
- The second line starts with `127.0.0.1`, which means "this same server".
- The last line is the size of the software copied from the ISO, about 35 GB.

**Full demonstration:** start with an empty server, connected only to a laptop with its Wi-Fi off. Install from the USB stick,
take the stick out, restart the server, and open OpenShift again. The ISO is then the only possible source.

## If something goes wrong

| What you see | What to do |
|---|---|
| The server starts its old system, or nothing | The USB stick wasn't chosen. Do step 5 again. Check UEFI is on and Secure Boot is off. |
| `ping` gets no answer | Is the cable in the right port, with a light on? Check your laptop's address (step 2). |
| The web page doesn't open | Wait longer; it is one of the last things to start. Then check the `hosts` line (step 7). |
| The installer starts again after the restart | The server started from the USB again. Restart it and choose its own disk in the boot menu. |
| Kafka, Postgres or Redis stay "Pending" | The second disk is missing or wasn't empty. |
| "Permission denied" with `ssh core@192.168.50.10` | SSH only works from the laptop whose key was used to build the ISO. |
