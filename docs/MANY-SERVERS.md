# Install many servers

One ISO always makes the **same** server: same name, same IP address, same password. Two of them on one network clash,
like two houses with the same number. Here are three ways to handle, for example, 10 servers.

| | Way 1: one cable at a time | Way 2: one ISO + a tiny file per server | Way 3: a router per server |
|---|---|---|---|
| ISOs to carry | 1 | 1, plus 2 MB per server | 1 |
| All servers on one network | No | **Yes** | Yes, behind their routers |
| Own IP address and password per server | No | **Yes** | IP yes, password **no** |
| Extra hardware | None | A normal switch | 10 small routers |
| Choose it when | They are never connected together | **Almost always** | You can't make the tiny files |

**About the names:** your laptop uses `api.sno.edge.lab` and `*.apps.sno.edge.lab`. The name `api-int.sno.edge.lab` is only
used by the server to talk to itself, so you never need to open it.

## Way 1: one cable at a time

Install all servers from the same USB stick. To use one, plug your laptop into **that** server. The address, the web page
and the password are the same for all of them. Never connect two of them to the same switch.

## Way 2: one ISO and a tiny file per server (recommended)

Only a very small part of the ISO is different per server: the address, the password and the certificates. We compared two
finished ISOs, and 44 KB of the 38 GB was different. So build the big part once and swap the small part.

### Make the files (Mac or Linux, in this repository)

First build the ISO once with `make iso`. Then run this. It takes about 3 minutes per server and needs little extra space.
Put your own free addresses in the list; they must all fit `SUBNET` in `site.mk`.

```sh
V=4.22.27
mkdir -p build/servers
i=0
for ip in 192.168.50.11 192.168.50.12 192.168.50.13; do
  i=$((i+1)); d=$PWD/build/servers/$(printf 'server%02d' $i)
  make iso V=$V NODE_IP=$ip OUT=$d CFG=$d-config || break
  dd if=$d/sno-$V.iso of=$d/server.bin bs=1048576 skip=6 count=2
  mv -f $d/sno-$V.iso build/servers/
  rm -rf $d-config
done
ls build/servers/*
```

You get **one** ISO and a folder per server with `server.bin`, `hosts`, `kubeconfig` and `kubeadmin-password`.
Write the number and address on a sticker on each server.

> **They belong together.** A `server.bin` only fits the ISO it was made with. Made a new ISO after changing operators?
> Make all the `server.bin` files again.

### Choose a server, then make the stick

**Windows:** put the small file into the ISO, then write the stick with Rufus. In PowerShell, in the `servers` folder:

```powershell
$b = [IO.File]::ReadAllBytes("$pwd\server02\server.bin")
$f = [IO.File]::OpenWrite("$pwd\sno-4.22.27.iso")
[void]$f.Seek(6MB, 'Begin'); $f.Write($b, 0, $b.Length); $f.Close()
```

**Linux:** write the whole ISO to the stick once. After that, only swap the small part, which takes a second.
**The wrong disk name damages the wrong disk.**

```sh
sudo dd if=server02/server.bin of=/dev/sdX bs=1048576 seek=6 conv=notrunc,fsync
```

Then install as usual. Swap the small part before **every** server, or you get two servers with the same address.

### Open the servers

All servers have the **same web address**, so your laptop must know which one you mean.

**One at a time:** put the line from that server's `hosts` file in your laptop's hosts file, and remove the other servers'
lines. Restart the browser after changing it.

**Several at once:** start a separate Chrome window for each server. No hosts file needed.

```powershell
# Windows
& "C:\Program Files\Google\Chrome\Application\chrome.exe" --user-data-dir="$env:TEMP\server02" --host-resolver-rules="MAP *.sno.edge.lab 192.168.50.12" https://console-openshift-console.apps.sno.edge.lab
```

```sh
# Mac
open -na "Google Chrome" --args --user-data-dir=/tmp/server02 --host-resolver-rules="MAP *.sno.edge.lab 192.168.50.12" https://console-openshift-console.apps.sno.edge.lab
```

**With `oc`:** use that server's own `kubeconfig` and say which address you mean:

```sh
oc --kubeconfig server02/kubeconfig --server=https://192.168.50.12:6443 --tls-server-name=api.sno.edge.lab get nodes
```

**Want a different web address per server instead?** Add `CLUSTER_NAME=sno$i` to the `make iso` line. The pages become
`...apps.sno1.edge.lab`, `...apps.sno2.edge.lab` and so on. Then all `hosts` lines can stay in your laptop together and you
need no tricks. This is the better choice if people will use these servers for longer.

## Way 3: a router per server

Every server keeps `192.168.50.10`, hidden behind its own small router.

- Router, server side: `192.168.50.1`
- Router, office side: a different address each, for example `10.0.0.11`, `10.0.0.12`
- Forward ports `443`, `6443` and `22` to `192.168.50.10`

Open them as in Way 2, but with the router's address, for example `MAP *.sno.edge.lab 10.0.0.12`.

> **Servers from the same ISO share one password and one admin file.** Whoever can open one can open all of them. That is
> also true for Way 1.

## What was tested

- Changing one ISO into another with the small file, with `dd` and with PowerShell: the result was identical.
- `oc` and the web page through a different address than the one inside the ISO.
- **Not tested:** installing several real servers next to each other, swapping the small part on a USB stick, and Way 3 with
  a real router.
