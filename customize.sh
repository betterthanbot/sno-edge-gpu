#!/usr/bin/env bash
# Adds the static network, hostname and cluster config to the live ignition, so a
# single ISO is enough. Usage: customize.sh live.ign static.nmconnection config.iso hostname
set -euo pipefail
b64() { base64 < "$1" | tr -d '\n'; }

jq --arg nm "$(b64 "$2")" --arg cfg "$(b64 "$3")" --arg host "$4" '
  def file($path; $mode; $src): {path: $path, mode: $mode, overwrite: true, contents: {source: $src}};
  def b64($d): "data:;base64," + $d;
  [ file("/etc/NetworkManager/system-connections/sno-static.nmconnection"; 384; b64($nm)),
    file("/etc/hostname"; 420; "data:," + $host),
    file("/etc/assisted/agentconfig.iso"; 420; b64($cfg)) ] as $new
  | .storage.files = ([.storage.files[]? | select(.path as $p | all($new[]; .path != $p))] + $new)
  # Attaching the loop device is enough: the installer has a udev rule on its label.
  | .systemd.units = ([.systemd.units[]? | select(.name != "sno-config.service")] + [{
      name: "sno-config.service", enabled: true,
      contents: "[Unit]\nDescription=Attach embedded cluster config\nAfter=systemd-udevd.service\n[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/bin/bash -c \"losetup --find --read-only /etc/assisted/agentconfig.iso\"\n[Install]\nWantedBy=multi-user.target\n"
    }])
' "$1"
