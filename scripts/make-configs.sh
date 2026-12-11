#!/bin/sh
# Makes the WireGuard keys and the three configs. Run it once:
#   docker compose run --rm keygen
# The configs contain private keys, so wg/ is in .gitignore.
set -e
cd /out

if [ -f hq-gw.conf ]; then
    echo "Configs already exist in wg/. Move them away first if you want new keys."
    exit 1
fi

umask 077
for name in hq-gw branch-gw laptop; do
    wg genkey | tee "$name.key" | wg pubkey > "$name.pub"
done

cat > hq-gw.conf <<EOF
[Interface]
Address = 10.99.0.1/24
ListenPort = 51820
PrivateKey = $(cat hq-gw.key)

# Branch office: its tunnel address and its whole LAN
[Peer]
PublicKey = $(cat branch-gw.pub)
AllowedIPs = 10.99.0.2/32, 10.2.0.0/24

# Laptop of a remote worker
[Peer]
PublicKey = $(cat laptop.pub)
AllowedIPs = 10.99.0.10/32
EOF

cat > branch-gw.conf <<EOF
[Interface]
Address = 10.99.0.2/24
PrivateKey = $(cat branch-gw.key)

[Peer]
PublicKey = $(cat hq-gw.pub)
Endpoint = 198.51.100.10:51820
AllowedIPs = 10.99.0.0/24, 10.1.0.0/24
# keeps the tunnel open even when nobody uses it
PersistentKeepalive = 25
EOF

# Split tunnel: only company networks go through the VPN, the rest of the laptop's traffic
# goes straight to the internet
cat > laptop.conf <<EOF
[Interface]
Address = 10.99.0.10/32
PrivateKey = $(cat laptop.key)

[Peer]
PublicKey = $(cat hq-gw.pub)
Endpoint = 198.51.100.10:51820
AllowedIPs = 10.99.0.0/24, 10.1.0.0/24, 10.2.0.0/24
PersistentKeepalive = 25
EOF

echo "Made hq-gw.conf, branch-gw.conf and laptop.conf in wg/"
