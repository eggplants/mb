#!/usr/bin/env bash
set -euo pipefail
vg="$1" size="$2"
lv="/dev/$vg/models"

if ! sudo lvs "$vg/models" &>/dev/null; then
  echo "prepare.sh: creating $lv ($size) in the free space of $vg" >&2
  sudo lvcreate --yes --size "$size" --name models "$vg"
fi
if [[ -z "$(sudo blkid -o value -s TYPE "$lv" || true)" ]]; then
  sudo mkfs.ext4 -q -L models "$lv"
fi

if [[ "$(systemctl show -p LoadState --value llama-server.service)" == loaded ]]; then
  sudo systemctl reset-failed llama-server.service || true
fi
