#!/bin/sh
# What may come out of the tunnel into the head office.
# The branch office is trusted like the head office. A remote laptop only gets the intranet page:
# if it is lost or infected, it should not be able to reach everything.
HQ=10.1.0.0/24
BRANCH=10.2.0.0/24
LAPTOP=10.99.0.10
INTRANET=10.1.0.20

# The tunnel has MTU 1420, the LANs 1500, but PCs still ask for 1460 byte TCP segments (MSS).
# Normally the gateway answers too big packets with ICMP "fragmentation needed" and the sender
# goes smaller. When I blocked that ICMP, small pages still opened but a 20 MB download hung
# with 0 bytes. Clamping the MSS to the tunnel MTU fixes it even when ICMP is blocked somewhere.
iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu

iptables -P FORWARD DROP
iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

# Offices to each other, both ways
iptables -A FORWARD -s $BRANCH -d $HQ -j ACCEPT
iptables -A FORWARD -s $HQ -d $BRANCH -j ACCEPT

# Laptop: only the intranet page
iptables -A FORWARD -s $LAPTOP -d $INTRANET -p tcp --dport 80 -j ACCEPT

# Everything else that comes out of the tunnel. A separate rule so it has its own counter.
iptables -A FORWARD -i wg0 -m comment --comment "from VPN, not allowed" -j DROP

echo "Firewall rules:"
iptables -L FORWARD -n -v --line-numbers
