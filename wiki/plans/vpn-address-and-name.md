# Plan: new VPN address + friendly name (#89)
<!-- Index: VPN address + friendly name (#89) || proposed -->

Status: done 2026-12-09 (#89): subnet 10.20.30.x and `claude.internal` via dnsmasq (decision 0035). Checked 2026-12-16: wg0 is 10.20.30.1/24, dnsmasq active, comms-app BIND default is 10.20.30.1. Step 4 (phone tunnel edit) is the user's and is not checked here. Related: decision [0031 WireGuard phone VPN](../decisions/0031-wireguard-phone-vpn.md).
Card: claude-comms#89. Related: decision
[0031 WireGuard phone VPN](../decisions/0031-wireguard-phone-vpn.md).

## Ask (user, #89)
"66.66 ... has superstitious attachment in my culture. So can we use
a different IP for the website? And maybe set up private dns and use
a friendly name".

## Design
1. New subnet. `setup-wireguard-server.sh` gets `WG_NET` (default:
   the new subnet) instead of the fixed `10.66.66`. Re-run it with the
   same phone public key (read from the current wg0.conf).
2. Friendly name (`claude.internal`, chosen) via a tiny DNS server on the server, VPN side only:
   - dnsmasq (AlmaLinux AppStream package, 2.90, `dnf info dnsmasq`).
   - Listens only on wg0 (`interface=wg0`, `bind-interfaces`).
   - Answers `NAME.home.arpa` with the server's VPN address; forwards
     every other name to the server's normal resolver.
   - `home.arpa` is the name space reserved for home networks
     (RFC 8375, https://www.rfc-editor.org/rfc/rfc8375), so it never
     clashes with a real website.
   - Suffix options (asked 2026-12-09, #89): `NAME.internal`
     (ICANN reserved it for private use, July 2024:
     https://www.iana.org/news/2024/proposed-private-use-tld) or
     `home.arpa`. Not `.local`: that is multicast DNS (RFC 6762),
     phones do not ask a normal DNS server for it.
   - Firewall: DNS (53) open on the VPN only, not the internet.
   - RAM: dnsmasq uses a few MB (to be measured after install).
3. comms-app: `BIND` default follows the new address; README and
   docs updated. firewalld zone `wg-phone` (8080/tcp, made by hand
   2026-12-08) now made by the script too, plus DNS. Old address stops working (one-time cut-over).
4. Phone (user, once): in the WireGuard app edit the tunnel:
   Address = new .2/32, DNS = new .1, AllowedIPs = new .1/32.
   Then open http://NAME.home.arpa:8080/.

## Steps (tests first)
1. Script: WG_NET + dnsmasq config + tests (fake tools), break test.
2. Vet dnsmasq (rule 6), decision record, dependencies index.
3. gsu-run plan (root): install dnsmasq, re-run the script, firewall.
4. User edits the phone tunnel; I check from the server side
   (`wg show` handshake, `dig @NEW.1 NAME.home.arpa`).
5. Changelog rows, lesson, reply on #89.

## Undo
Re-run the script with `WG_NET=10.66.66`;
`systemctl disable --now dnsmasq`; phone back to the old values.
