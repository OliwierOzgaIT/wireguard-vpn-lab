#!/bin/sh
# Traffic for the head office may only leave through the tunnel.
# With the tunnel down, the branch gateway sent it to its normal default gateway instead,
# unencrypted (I saw the SYN packets in tcpdump). These rules drop it, so nothing leaves
# without encryption. I first used REJECT so the PC would get an error right away, but in this
# lab the gateway never sent the ICMP answer, so the PC waited for a timeout anyway.
iptables -A FORWARD -d 10.1.0.0/24 ! -o wg0 -m comment --comment "HQ only through the tunnel" -j DROP
iptables -A FORWARD -d 10.99.0.0/24 ! -o wg0 -m comment --comment "VPN only through the tunnel" -j DROP

# Same MSS fix as at the head office, for connections started from the branch
iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
