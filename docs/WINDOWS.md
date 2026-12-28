# Install from a Windows laptop

Use this if your laptop runs Windows. You don't need any scripts from this repository, only the **`out` folder**
(4 files: `sno-4.22.27.iso`, `hosts`, `kubeconfig`, `kubeadmin-password`).

*The Windows steps have not been tested on a real Windows laptop yet.*

> **Warning: installing erases the server.** Unplug every disk you want to keep.

**Which one are you?**

- The server is **empty**, or you can stand in front of it: do [A](#a-windows-laptop-to-an-empty-server). This also works
  if RHEL is on the server, and it is the easiest way.
- The server **runs RHEL** and you want to do it over the network: do [B](#b-windows-laptop-to-a-server-that-runs-rhel).

**Before you start**

- You need **administrator rights** on the laptop.
- Turn off any VPN. It can block the connection to the server.
- Copying the ISO with a USB drive? It must be formatted as **exFAT** or **NTFS**. FAT32 can't hold a file this big.

## Give your laptop a fixed (static) IP address

Normally a router gives your laptop an address. On a single cable to the server **there is no router**, so you must type
the address in yourself. Always use a fixed address for this.

| | Address |
|---|---|
| Server | `192.168.50.10` (the number at the start of the `hosts` file) |
| Your laptop | `192.168.50.20` |
| Subnet mask | `255.255.255.0` |
| Gateway and DNS | **leave empty** |

The first three numbers must be the same on both. The last number must be **different**.

1. Plug the network cable from the laptop into the server.
2. Press Start, type `PowerShell`, right-click it and choose **Run as administrator**.
3. Find the name of the cable connection. It is often `Ethernet`:

   ```powershell
   Get-NetAdapter
   ```

4. Set the address (change `Ethernet` if yours has another name):

   ```powershell
   netsh interface ipv4 set address name="Ethernet" static 192.168.50.20 255.255.255.0
   ```

5. Check it. You should see `192.168.50.20`:

   ```powershell
   ipconfig
   ```

**When you are finished with the server,** go back to normal, or your office network may not work on this cable:

```powershell
netsh interface ipv4 set address name="Ethernet" dhcp
```

## A. Windows laptop to an empty server

1. Put a **64 GB USB stick** in the laptop. **It will be erased.**
2. Open [Rufus](https://rufus.ie). Choose the stick, choose `sno-4.22.27.iso`, and press **Start**.
3. When it asks, choose **DD Image** mode. The other mode does not work.
4. Windows may then say the stick must be formatted. Choose **Cancel**. The stick is fine.
5. Get the server ready and start it from the stick: [steps 4 and 5A of the install guide](INSTALL.md#4-get-the-server-ready).
6. Wait 1 to 2 hours, then [open OpenShift](#open-openshift).

## B. Windows laptop to a server that runs RHEL

RHEL is only used to write the USB stick and restart. **The install can erase RHEL and everything on that disk.**

1. **On the server,** plug in an empty 64 GB USB stick. Then find the network connection and give RHEL the same address the
   new OpenShift will have, so your laptop's address stays right the whole time:

   ```sh
   nmcli device                      # find the cable's CONNECTION name
   sudo nmcli connection modify "<CONNECTION>" ipv4.method manual ipv4.addresses 192.168.50.10/24
   sudo nmcli connection up "<CONNECTION>"
   df -h /var/tmp                    # needs 40 GB free
   ```

   Do this at the server itself. Over the network you would cut your own connection.

2. **On the laptop,** open PowerShell in the `out` folder and copy the ISO. Use your own RHEL user name:

   ```powershell
   scp .\sno-4.22.27.iso <user>@192.168.50.10:/var/tmp/
   ```

3. Check that the copy is good. Both long codes must be the same (Windows shows capital letters, that's fine):

   ```powershell
   Get-FileHash .\sno-4.22.27.iso
   ssh <user>@192.168.50.10 sha256sum /var/tmp/sno-4.22.27.iso
   ```

4. Log in with `ssh <user>@192.168.50.10`, write the stick and start from it:
   [steps 2 to 4 of 5B in the install guide](INSTALL.md#b-the-server-is-already-running-rhel).
   The ISO is at `/var/tmp/sno-4.22.27.iso`.
5. Check the server settings too: UEFI on, Secure Boot off ([step 4](INSTALL.md#4-get-the-server-ready)).
6. Wait 1 to 2 hours, then [open OpenShift](#open-openshift).

## Open OpenShift

1. Teach Windows the server's name. In PowerShell **as administrator**, go to the `out` folder with `cd`, then:

   ```powershell
   Add-Content "$env:SystemRoot\System32\drivers\etc\hosts" ("`r`n" + (Get-Content .\hosts -Raw))
   ```

2. Check that the server answers. `TcpTestSucceeded` must be `True`:

   ```powershell
   Test-NetConnection 192.168.50.10 -Port 443
   ```

   `False`? If the install has only just finished, wait 10 minutes and try again.

3. Open <https://console-openshift-console.apps.sno.edge.lab> in your browser. At the certificate warning, choose
   **Advanced**, then **Proceed**. It may ask twice.
4. User name: `kubeadmin`. Password:

   ```powershell
   Get-Content .\kubeadmin-password
   ```

Then read the note about [leaving the server on for 24 hours](INSTALL.md#8-open-openshift).

## Optional: use `oc` on Windows

Download `openshift-client-windows.zip` from
<https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/4.22.27/> **while you still have internet**, and unpack
`oc.exe` into the `out` folder. Then:

```powershell
$env:KUBECONFIG = "$pwd\kubeconfig"
.\oc.exe get nodes
.\oc.exe get pods -A
```

## Building the ISO on Windows

Build it on a Mac or a Linux computer and copy the `out` folder to the Windows laptop. The build doesn't run in PowerShell.
It may work inside WSL2 (Linux inside Windows), but nobody has tried it.

## If something goes wrong

| What you see | What to do |
|---|---|
| `ping 192.168.50.10` gets no answer | Check the cable, then `ipconfig`. Your laptop must have `192.168.50.20`. |
| Ping works, but the web page doesn't open | Turn off VPN and any browser proxy. Check the last line of the `hosts` file. Wait 10 minutes. |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | Expected after RHEL became OpenShift. Run `ssh-keygen -R 192.168.50.10`. |
| `Permission denied` with `ssh core@192.168.50.10` | SSH only works with the key that was used to build the ISO. Use the web page instead. |
