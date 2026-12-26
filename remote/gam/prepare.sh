#!/usr/bin/env bash
# The pre-packages hook: runs before packages, files and services on every `mise bootstrap`, so it
# must be safe to repeat. Usage: prepare.sh <vg> <lv size>
# - Creates the models LV with its file system before the services step, where starting
#   llama-server.service mounts it (RequiresMountsFor=); a missing device would fail that start.
# - Clears llama-server's start limit, so a run that fixes its arguments can start it again.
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
  sudo systemctl reset-failed llama-server.service || true # not failed: nothing to clear
fi
