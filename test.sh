#!/bin/bash
# Checks the tunnels and the firewall. The same things I tested by hand while building the lab.
export MSYS_NO_PATHCONV=1   # Git Bash on Windows would otherwise rewrite paths inside the commands

passed=0
failed=0

check() {
    local name="$1" host="$2" cmd="$3"
    if docker compose exec -T "$host" sh -c "$cmd" >/dev/null 2>&1; then
        echo "OK    $name"
        passed=$((passed + 1))
    else
        echo "FAIL  $name"
        failed=$((failed + 1))
    fi
}

intranet="curl -s --max-time 5 http://10.1.0.20/ | grep -q 'Head Office Intranet'"

# Right after start, or after a gateway restart, the tunnels may still be coming up.
# The laptop has its own tunnel and needs its own new handshake, so wait for both.
for host in branch-pc laptop; do
    for i in $(seq 1 30); do
        docker compose exec -T "$host" sh -c "$intranet" 2>/dev/null && break
        sleep 2
    done
done

check "branch PC opens the head office intranet"   branch-pc "$intranet"
check "head office server reaches the branch PC"   hq-server "ping -c 1 -W 2 10.2.0.20"
check "offices may use SSH between them"           branch-pc "nc -z -w 3 10.1.0.20 22"
check "laptop opens the head office intranet"      laptop    "$intranet"
check "laptop cannot use SSH in the head office"   laptop    "! nc -z -w 3 10.1.0.20 22"
check "laptop cannot reach the branch office"      laptop    "! ping -c 1 -W 2 10.2.0.20"
check "a 20 MB download works through the tunnel"  branch-pc "curl -s -o /dev/null --max-time 20 http://10.1.0.20/big.bin"

# Between the gateways there should only be WireGuard packets, never the page itself
docker compose exec -T branch-gw sh -c '
    IF=$(ip -o -4 addr show | awk "/198.51.100.20/ {print \$2}")
    timeout 4 tcpdump -i $IF -nn -A "host 198.51.100.10" > /tmp/outside.txt 2>/dev/null &'
sleep 1
docker compose exec -T branch-pc sh -c "$intranet"
sleep 4
check "on the internet the traffic is encrypted"   branch-gw "grep -q 'UDP' /tmp/outside.txt && ! grep -q 'Head Office' /tmp/outside.txt"

# With the tunnel down, nothing for the head office may leave the branch unencrypted
docker compose exec -T branch-gw sh -c 'wg-quick down wg0 >/dev/null 2>&1; timeout 5 tcpdump -i any -nn -Q out "dst host 10.1.0.20" > /tmp/leak.txt 2>/dev/null &'
sleep 1
docker compose exec -T branch-pc sh -c "curl -s --max-time 2 http://10.1.0.20/ >/dev/null"
sleep 4
# look for packet lines: the file was never quite empty (1 byte), so "-s" said there was a leak
check "tunnel down: nothing leaves unencrypted"    branch-gw "! grep -q '> 10.1.0.20' /tmp/leak.txt"
docker compose exec -T branch-gw sh -c 'wg-quick up wg0 >/dev/null 2>&1'

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
