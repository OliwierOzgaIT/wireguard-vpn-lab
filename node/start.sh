#!/bin/sh
# One image for the gateways, the laptop and the branch PC. What it does depends on what is mounted.

# Machines in an office LAN: send traffic for the other networks to the local VPN gateway
for net in $ROUTES; do
    ip route add "$net" via "$VPN_GATEWAY"
done

# Gateways and the laptop: bring up the tunnel
if [ -f /etc/wireguard/wg0.conf ]; then
    wg-quick up wg0
fi

# Gateways: their own firewall rules
if [ -f /etc/firewall.sh ]; then
    sh /etc/firewall.sh
fi

exec sleep infinity
