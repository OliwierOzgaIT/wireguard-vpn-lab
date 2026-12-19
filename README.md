# WireGuard VPN Lab

A company with a head office and a branch office, connected by a WireGuard site-to-site tunnel, and a remote worker who connects from home with a laptop. Everything runs in Docker. The head office gateway has a firewall: the branch office can reach the whole head office network, the laptop only the intranet page. I also tested what happens when a laptop is lost, when the tunnel goes down, and when ICMP is blocked somewhere on the way.

## The setup

| Network | Subnet | Who is there |
|---|---|---|
| internet | 198.51.100.0/24 (a range reserved for documentation) | both gateways and the laptop |
| head office LAN | 10.1.0.0/24 | `hq-gw`, `hq-server` (intranet page and SSH) |
| branch office LAN | 10.2.0.0/24 | `branch-gw`, `branch-pc` |
| tunnel addresses | 10.99.0.0/24 | `hq-gw` .1, `branch-gw` .2, `laptop` .10 |

The two offices and the laptop only meet on the "internet" network, so the only way from one LAN to the other is through WireGuard.

- `branch-gw` keeps the tunnel to the head office open all the time (`PersistentKeepalive = 25`).
- `laptop` uses a split tunnel: only the company networks go through the VPN, the rest of its traffic goes straight to the internet.
- The PCs and servers in the LANs know nothing about the VPN. They only have a route to the other networks through their local gateway.

## Firewall

On `hq-gw` ([hq-gw/firewall.sh](hq-gw/firewall.sh)):

- branch office and head office: everything, both ways
- laptop: only the intranet page (port 80 on `hq-server`)
- anything else coming out of the tunnel is dropped

The idea is that a laptop at someone's home is more likely to be lost or infected than a computer in the office, so it gets only what the person needs.

On `branch-gw` ([branch-gw/firewall.sh](branch-gw/firewall.sh)) there is a rule that head office traffic may only leave through the tunnel (see the problems below).

## Run it

You need Docker with Compose and Bash (on Windows, Git Bash works).

```bash
git clone https://github.com/OliwierOzgaIT/wireguard-vpn-lab.git
cd wireguard-vpn-lab
docker compose run --rm keygen     # makes the keys and the three configs in wg/
docker compose up -d --build
bash test.sh
```

The configs contain private keys, so `wg/` is in `.gitignore`. Every person who clones the repo makes their own.

```
OK    branch PC opens the head office intranet
OK    head office server reaches the branch PC
OK    offices may use SSH between them
OK    laptop opens the head office intranet
OK    laptop cannot use SSH in the head office
OK    laptop cannot reach the branch office
OK    a 20 MB download works through the tunnel
OK    on the internet the traffic is encrypted
OK    tunnel down: nothing leaves unencrypted

9 passed, 0 failed
```

To look at the tunnel:

```bash
docker compose exec hq-gw wg show
```

```
peer: p/epuGB2eb/dFaeMRpvTph1/GbPgeG25riF52T43Hzo=
  endpoint: 198.51.100.20:57730
  allowed ips: 10.99.0.2/32, 10.2.0.0/24
  latest handshake: 24 seconds ago
  transfer: 1.41 KiB received, 1.40 KiB sent
```

## What I tested by hand

**Is it really encrypted?** I recorded traffic on `branch-gw` while `branch-pc` opened the intranet. On the internet side there were only UDP packets to port 51820, and the text of the page was not in any of them. Inside the tunnel (`wg0`) the same connection was plain HTTP with the page in it.

**A lost laptop.** [scripts/revoke.sh](scripts/revoke.sh) removes the laptop's key from the head office config and from the running tunnel. The laptop loses access right away, also after a restart of the gateway, and the branch office keeps working. A copy of the old config stays next to it, in case the wrong device was removed.

```bash
bash scripts/revoke.sh laptop
```

On Linux run it with `sudo`. The files in `wg/` belong to root there, so a normal user cannot read or change them.

**Head office gateway restart.** The branch office came back on its own after 7 to 13 seconds, without touching anything on the branch side.

**MTU.** The tunnel has MTU 1420 and the LANs 1500, and in the recording the PCs still asked for 1460 byte TCP segments. A 20 MB download worked anyway, because the gateway answered too big packets with ICMP "fragmentation needed" and the server remembered MTU 1420 for that route (`ip route get 10.2.0.20` showed `mtu 1420`). Then I blocked that ICMP on `hq-gw`, which happens on badly set up firewalls. The small intranet page still opened, but the 20 MB download hung with 0 bytes until curl gave up. With MSS clamping on the gateways (`TCPMSS --clamp-mss-to-pmtu`) the download worked again even with ICMP blocked, so both gateways have it now. To test from a clean state I had to recreate the server container each time, because inside a container the route cache cannot be cleared (`/proc/sys` is read only).

## Security choices

This is a home lab, not a certified or audited system. I used CIS Controls v8.1, NIST CSF 2.0 and ISO/IEC 27001:2022 (Annex A) as a checklist, starting with basic cyber hygiene (CIS IG1). In NIST terms this lab is about Protect.

| What I did | Why this way | Based on |
|---|---|---|
| Head office traffic leaves the branch only through WireGuard. When the tunnel is down, `branch-gw` drops it | Without the drop rule the branch sent it to its normal gateway, unencrypted, when the tunnel was down. I saw the SYN packets in tcpdump. `test.sh` checks both: only UDP on the internet side, and no leak with the tunnel down | CIS 3.10, NIST PR.DS-02, ISO A.8.24 |
| The laptop only gets the intranet page. `hq-gw` drops everything else that comes out of the tunnel | A laptop at home is easier to lose or infect than an office PC. With full access, a stolen laptop could also reach SSH and the branch office | CIS 13.4, NIST PR.IR-01, ISO A.8.22 |
| `revoke.sh` takes a device off the VPN both in the config file and in the running tunnel | Removing it only from the running tunnel let the lost laptop back in after a restart of the gateway | CIS 6.2, NIST PR.AA-05, ISO A.5.18 |
| Keys are made on each clone by `keygen`, `wg/` is in `.gitignore`, and each gateway and the laptop mount only their own config, read only | Keys in the repo would let anyone who cloned it join the VPN. If someone breaks into one container, they cannot read the keys of the other devices | CIS 5.2, NIST PR.AA-01, ISO A.5.17 |
| No port is published on the host. The VPN port 51820 is only open on the lab's own "internet" network | Nothing in the lab can be reached from the home network. In a real office only the gateway's VPN port would face the internet | CIS 12.2, NIST PR.IR-01, ISO A.8.22 |
| Supported Alpine with a full number, `alpine:3.25.1`, never `latest` | Alpine 3.20 lost support on 1 April 2026, so its packages (WireGuard tools, iptables, nginx, OpenSSH) got no more security fixes. With `latest` the lab could change on the next build without any change in the repo | CIS 2.2, NIST PR.PS-02, ISO A.8.8 |

**Not covered here:** keys made on each device (here one script makes all of them on one computer), a second factor for VPN users, logging of dropped packets (the gateways only count them), HTTPS for the intranet inside the tunnel.

## Problems I ran into

- **The lost laptop came back after a restart.** At first I removed the laptop with `wg set wg0 peer ... remove`. It lost access, but after a restart of `hq-gw` it could open the intranet again, because its key was still in the config file and was read again on start. `revoke.sh` now removes it from both places.
- **With the tunnel down, branch traffic left unencrypted.** I stopped the tunnel on `branch-gw` and recorded what happened when `branch-pc` opened the intranet: the SYN packets for 10.1.0.20 went out to the normal default gateway. In the lab Docker drops them, but on a real router they would go to the internet provider, unencrypted. Now `branch-gw` drops head office traffic that does not go out through `wg0`.
- **REJECT did not send anything back.** For that rule I first used REJECT, so the PC would get an error right away instead of waiting. The rule counted the packets, but tcpdump showed no ICMP answer leaving the gateway at all, and curl waited for its timeout anyway. I did not find out why, so it is DROP now. What matters is that nothing leaves without the tunnel.
- **My test reported a leak that was not there.** The check was "the tcpdump output file is empty". The file always had one byte, an empty line, so the test failed even though the drop rule had caught the packets and nothing went out. Now it looks for actual packets to 10.1.0.20. I also checked that the test fails when I remove the drop rules.
- **The branch looked broken after a gateway restart.** My first check waited 10 seconds after restarting `hq-gw` and said the branch had no access. Measuring it properly showed the branch needs about 13 seconds to notice and make a new handshake, so I only had to wait longer.
- **Right after a gateway restart the laptop check failed.** `test.sh` waited only until the branch PC could open the intranet. The laptop has its own tunnel and needs its own new handshake, so its first request timed out. Now the test waits for both tunnels before it starts.
- **On Linux the offices could not reach each other.** With Docker Desktop on Windows all tests passed. On a Linux host with Docker 29 five of nine failed. Docker on Linux drops packets that come to a container from another Docker network, so packets for the other office never got to my gateway. Now the two office networks trust each other's bridge (`trusted_host_interfaces` in `docker-compose.yml`). I checked it on Docker 26, 27, 28 and 29.

## What I learned

- How WireGuard works: a key pair per device, peers, `AllowedIPs` as both the routing table and the filter, `Endpoint`, `PersistentKeepalive`
- Site-to-site and remote access VPN, and split tunnel versus sending everything through the VPN
- Routing across a VPN: the LAN machines need a route back through their gateway
- Giving remote users only what they need, and taking access away properly
- What MTU and MSS are, why big transfers can hang while small pages work, and what MSS clamping does
- Checking with tcpdump instead of assuming, both that traffic is encrypted and that nothing leaks when the tunnel is down
