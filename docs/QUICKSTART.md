# Quick start: the shortest version

Do the steps in order. Something unclear or not working? The [install guide](INSTALL.md) explains every step.

**You need:** a Mac or Linux computer with internet and 150 GB free, a 64 GB USB stick, one network cable, and a server
with 2 empty disks.

> **Warning: this erases the USB stick and the server.**

## Part 1: in the office, with internet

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

**Step 6. Write the USB stick.** Find its name first. **The wrong name erases the wrong disk.**

```sh
diskutil list external                                  # Mac: find the name
make usb DISK=/dev/diskN                                # Mac: write it

lsblk -o NAME,SIZE,TRAN,MODEL                           # Linux: find the name (it says usb)
sudo make usb DISK=/dev/sdX                             # Linux: write it
```

**Step 7. Pack your bag:** the USB stick, the network cable, and the laptop with the folder `build/4.22.27/out` on it.

## Part 2: at the server, no internet

**Step 8. Connect** the server to your laptop with the cable. Turn off the laptop's Wi-Fi.

**Step 9. Set up the server.** Switch it on, open its settings (often **F2** or **Del**), and set:
UEFI **on**, Secure Boot **off**, clock to **UTC** time.

**Step 10. Start from the stick.** Plug it in, restart, open the boot menu (often **F11** or **F12**), choose the stick.

**Step 11. Wait 1 to 2 hours.** Don't switch it off and don't remove the stick.

## Part 3: open it

**Step 12. Give your laptop a fixed address** in its network settings:
IP address `192.168.50.20`, subnet mask `255.255.255.0`, gateway empty. ([Show me how](INSTALL.md#7-connect-your-laptop))

**Step 13. Teach your laptop the server's name.**

```sh
sudo sh -c 'cat build/4.22.27/out/hosts >> /etc/hosts'
```

**Step 14. Open the web page:** <https://console-openshift-console.apps.sno.edge.lab>. At the warning choose **Advanced**,
then **Proceed**. The user is `kubeadmin`. To see the password:

```sh
cat build/4.22.27/out/kubeadmin-password
```

**Step 15. Finished.** When the home page shows everything healthy, take the stick out. Leave the server on for at least
24 hours.

## Other situations

- Windows laptop at the server: [Windows guide](WINDOWS.md)
- More than one server: [Many servers](MANY-SERVERS.md)
- What is happening inside: [the big picture](ARCHITECTURE.md)
