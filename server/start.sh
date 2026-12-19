#!/bin/sh
# Replies to the branch office and to VPN users have to go back through the VPN gateway
for net in $ROUTES; do
    ip route add "$net" via "$VPN_GATEWAY"
done

# a 20 MB file for testing big downloads through the tunnel (MTU problems only show up there)
dd if=/dev/urandom of=/var/www/intranet/big.bin bs=1M count=20 2>/dev/null

# -D -e: sshd writes to the container log, so failed logins show up in "docker compose logs".
# As a normal daemon it would log to syslog, and there is no syslog in this container.
/usr/sbin/sshd -D -e &
exec nginx -g "daemon off;"
