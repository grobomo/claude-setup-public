# 0035: dnsmasq for the VPN friendly name
<!-- Index: 0035: dnsmasq for the VPN friendly name -->

Status: accepted 2026-12-09 CST (user, #89: ".internal",
"10.20.30 is good"). Extends
[0031 WireGuard phone VPN](0031-wireguard-phone-vpn.md).

## Context
The phone reaches the web app by IP only. The user asked for a
different subnet and a friendly name ("private dns").

## Options
1. dnsmasq on the server, VPN address only (chosen).
2. Phone hosts entry: iOS has no editable hosts file.
3. Public DNS record pointing to a private IP: leaks the setup and
   needs a real domain.

## Choice
- Subnet 10.20.30.0/24: server .1, phone .2.
- Name `claude.internal`. `.internal` is reserved for private use
  (ICANN, 2024: https://www.iana.org/news/2024/proposed-private-use-tld).
- dnsmasq config (setup-wireguard-server.sh v2):
  `listen-address=NET.1` (no loopback: dnsmasq(8), --listen-address),
  `bind-dynamic` (wg0 may appear after dnsmasq starts),
  `address=/NAME/NET.1`, `local=/internal/` (other .internal names
  never go upstream), `domain-needed`, `bogus-priv`.
- Firewall: DNS only in the firewalld zone `wg-phone` (wg0 only).

## Software review (rule 6)
- Package: dnsmasq 2.90-8.el10_3.1, AlmaLinux AppStream.
  `rpm -K`: digests signatures OK. Upstream thekelleys.org.uk
  (since 2001); Red Hat maintains the RHEL build.
- Track record: RPM changelog shows Red Hat CVE fixes through
  2026-11-30 (e.g. CVE-2026-133730, CVE-2026-2291). We use DNS
  only, no DHCP (the DHCPv6/relay CVEs do not apply).
- Scripts: preinstall adds system user/group `dnsmasq` (nologin);
  postinstall only registers the unit. Default config:
  `local-service=host` (localhost only) + `conf-dir=/etc/dnsmasq.d`.
- Permissions: runs as user dnsmasq; port 53 on the VPN address.
- Exposure: not reachable from the internet (address + zone).
- Checked: generated config passes `dnsmasq --test` with the
  RPM's own binary (run unpacked, not installed).

## Undo
`WG_NET=10.66.66 sh setup-wireguard-server.sh`;
`systemctl disable --now dnsmasq`; phone tunnel back.
