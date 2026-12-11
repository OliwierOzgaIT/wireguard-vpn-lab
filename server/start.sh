#!/bin/sh
# Replies to the branch office and to VPN users have to go back through the VPN gateway
for net in $ROUTES; do
    ip route add "$net" via "$VPN_GATEWAY"
done

# a 20 MB file for testing big downloads through the tunnel (MTU problems only show up there)
dd if=/dev/urandom of=/var/www/intranet/big.bin bs=1M count=20 2>/dev/null

/usr/sbin/sshd
exec nginx -g "daemon off;"
