# Quick start

Condensed steps. Details and troubleshooting are in the [install guide](INSTALL.md).

**You need:** a Mac or Linux computer with internet and 150 GB free, a 64 GB USB stick, one network cable, and a server
with 2 empty disks.

> **Warning: this erases the USB stick and the server.**

## Part 1: Build (internet required)

**Step 1. Install the tools.**

```sh
brew install podman jq                                  # Mac
sudo dnf install -y podman jq make perl curl git        # Linux (RHEL or Fedora)
```

**Step 2. Get this project.**

```sh
git clone https://github.com/betterthanbot/sno-edge-gpu.git
cd sno-edge-gpu
```

**Step 3. Get your Red Hat login file.** Download it from <https://console.redhat.com/openshift/install/pull-secret> and
save it in this folder as `pull-secret.json`.

**Step 4. Make a key, if you don't have one.** If it says the file already exists, answer `n`.

```sh
ssh-keygen -t rsa
```

**Step 5. Build the installer.** Takes about 1 hour on fast internet. Keep the laptop plugged in and open.

```sh
make iso                                                # Mac
sudo make iso SSH_KEY_FILE=$HOME/.ssh/id_rsa.pub        # Linux
```

You are done when you see `Done. Take this folder to the edge PC`.

**Step 6. Write the USB stick.** Not needed for an [iDRAC install](INSTALL.md#d-remote-idrac-virtual-dvd). **The wrong name erases the wrong disk.**

```sh
diskutil list external                                  # Mac: find the name
make usb DISK=/dev/diskN                                # Mac: write it

lsblk -o NAME,SIZE,TRAN,MODEL                           # Linux: find the name (it says usb)
sudo make usb DISK=/dev/sdX                             # Linux: write it
```

**Step 7. Take to the server:** the USB stick, a network cable, and a laptop with the `build/4.22.27/out` folder.

## Part 2: Install (no internet)

**Step 8. Connect** the server to your laptop with the cable. Turn off the laptop's Wi-Fi.

**Step 9. Set up the server.** Switch it on, open its settings (often **F2** or **Del**), and set:
UEFI **on**, Secure Boot **off**, clock to **UTC** time.

**Step 10. Boot the ISO.**

- **USB:** plug in the stick, restart, open the boot menu (often **F11** or **F12**), choose the stick.
- **iDRAC:** Virtual Console > **Virtual Media > Connect Virtual Media** > **Map CD/DVD** > choose the ISO > **Map Device**.
  Then **Boot > Virtual CD/DVD/ISO**, and **Power > Reset System**. [Requirements](INSTALL.md#d-remote-idrac-virtual-dvd)

**Step 11. Wait 1 to 2 hours.** Keep the server on and the install media connected.

## Part 3: Connect

**Step 12. Give your laptop a fixed address** in its network settings:
IP address `192.168.50.20`, subnet mask `255.255.255.0`, gateway empty. ([Details](INSTALL.md#7-connect-your-laptop))

**Step 13. Add the server's names to the hosts file.**

```sh
sudo sh -c 'cat build/4.22.27/out/hosts >> /etc/hosts'
```

**Step 14. Open the web page:** <https://console-openshift-console.apps.sno.edge.lab>. At the warning choose **Advanced**,
then **Proceed**. The user is `kubeadmin`. To see the password:

```sh
cat build/4.22.27/out/kubeadmin-password
```

**Step 15. Finish.** When the overview page shows the cluster as healthy, remove the install media. Leave the server on for at least
24 hours.

## Other situations

- Windows laptop at the server: [Windows guide](WINDOWS.md)
- More than one server: [Many servers](MANY-SERVERS.md)
- Design: [Architecture overview](ARCHITECTURE.md)
