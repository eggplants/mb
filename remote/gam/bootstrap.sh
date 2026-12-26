#!/usr/bin/env bash
# The bootstrap task: runs at the end of every `mise bootstrap`, so it must be safe to repeat.
# By now [bootstrap.*] in mise.toml has installed the packages and tools and written the files
# and units. The environment comes from [env] in mise.toml.
set -euo pipefail
log() { echo "bootstrap.sh: $*" >&2; }

# 1. The models volume: prepare.sh (the pre-packages hook) creates it, /etc/fstab has its entry
#    ([bootstrap.files]), and starting llama-server.service in the services step mounts it
if ! mountpoint -q "$MODELS_MOUNT"; then
  sudo systemctl daemon-reload
  sudo mount --mkdir "$MODELS_MOUNT"
fi
[[ "$(stat -c %U "$MODELS_MOUNT")" == "$USER" ]] || sudo chown "$USER:$USER" "$MODELS_MOUNT"

# 2. GTT limit: /etc/default/grub.d/90-llama.cfg is written by [bootstrap.files]
if sudo test /etc/default/grub.d/90-llama.cfg -nt /boot/grub/grub.cfg; then
  log "regenerating grub.cfg"
  sudo update-grub
fi

# 3. The API key, generated here once and never printed (`mise run gam:api-key` reads it)
keys=/etc/llama-server/api-keys
if ! sudo test -s "$keys"; then
  log "generating the API key in $keys"
  openssl rand -hex 32 | sudo install -m 0640 -o root -g "$USER" /dev/stdin "$keys"
fi

if [[ "$(timedatectl show -p Timezone --value)" != Asia/Tokyo ]]; then
  sudo timedatectl set-timezone Asia/Tokyo
fi

# 4. Start the download, or the server on a first run (llama.cpp came after the services step)
state() { systemctl show -p ActiveState --value "$1"; }
missing=0
for marker in $MODEL_MARKERS; do
  [[ -e "$marker" ]] || missing=1
done
if ((missing)); then
  if [[ "$(state llama-model)" != activating ]]; then
    if [[ "$(systemctl show -p NeedDaemonReload --value llama-model)" == yes ]]; then
      sudo systemctl daemon-reload
    fi
    sudo systemctl start --no-block llama-model.service
  fi
  log "downloading the models in the background; follow it with 'mise run gam:logs'"
elif [[ "$(state llama-server)" != active ]]; then
  sudo systemctl start --no-block llama-server.service
fi

# 5. What still needs a reboot or the BIOS
mem_kib="$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)"
if ((mem_kib < $(numfmt --from=iec --to-unit=1024 "$MIN_MEMORY"))); then
  log "WARNING: MemTotal is $((mem_kib / 1048576)) GiB, below $MIN_MEMORY: set the iGPU's UMA frame buffer to its minimum in the BIOS (README.md); llama-server stays off until then"
fi
if ! grep -qw "ttm.pages_limit=$TTM_PAGES_LIMIT" /proc/cmdline; then
  log "WARNING: reboot to apply ttm.pages_limit=$TTM_PAGES_LIMIT"
fi
log "llama-model is $(state llama-model), llama-server is $(state llama-server) (port $LLAMA_PORT)"
