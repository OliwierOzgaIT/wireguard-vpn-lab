#!/bin/bash
# Takes a device off the VPN for good, for example a lost laptop:
#   bash scripts/revoke.sh laptop
# Removing the peer only from the running tunnel (wg set ... remove) is not enough.
# After a restart of the gateway it was read again from the config file and the laptop was back in.
set -euo pipefail
export MSYS_NO_PATHCONV=1   # Git Bash on Windows would otherwise rewrite paths inside the commands

name=${1:?usage: revoke.sh DEVICE_NAME}
key=$(cat "wg/$name.pub")

# keep the old config, in case the wrong device was removed
cp wg/hq-gw.conf "wg/hq-gw.conf.$(date +%F_%H%M%S).bak"

# The config is made of blocks separated by empty lines. Keep every block except the one with this key.
# Written back with ">" into the same file, because the container has this file mounted.
awk -v key="$key" 'BEGIN { RS = ""; ORS = "\n\n" } index($0, key) == 0' wg/hq-gw.conf > wg/hq-gw.conf.new
cat wg/hq-gw.conf.new > wg/hq-gw.conf
rm wg/hq-gw.conf.new

# and from the running tunnel, so it works right away without a restart
docker compose exec -T hq-gw wg set wg0 peer "$key" remove

echo "$name removed from the VPN"
