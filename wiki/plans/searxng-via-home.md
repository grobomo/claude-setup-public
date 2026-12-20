# Plan: SearXNG searches leave from home (#151)
<!-- Index: SearXNG searches leave from home (#151) || draft, waiting on answers -->

Status: waiting on user: #151 answers (which home box, slower search OK; no always-on box yet). Draft 2026-12-11; nothing built.

## Goal
A self-hosted search engine (SearXNG) on the server, whose searches reach Google/Bing from the user's home internet line instead of the server's datacenter address (datacenter addresses get blocked or CAPTCHAs more often -- community opinion, see below).

## Idea (leaning)
- The home box joins the existing WireGuard VPN as one more peer (`manage-wireguard-peers.sh add home KEY`, #169) with `PersistentKeepalive`, so it dials out: no port forward at home, works behind CGNAT (carrier-grade NAT: many homes share one public address).
- The home box runs a small SOCKS5 proxy that listens only on its VPN address.
- SearXNG sends engine requests through it: `outgoing.proxies: {"all://": ["socks5h://HOME_VPN_IP:1080"]}`. `socks5h` = the proxy also does the DNS lookups, so they leave from home too. Source: [SearXNG outgoing settings](https://docs.searxng.org/admin/settings/settings_outgoing.html).
- No routing changes on the server (IP forwarding stays off; the phone zone stays as is).

## Open
- Image proxy (`server.image_proxy`): the docs do not say whether its fetches use `outgoing.proxies` ([server settings](https://docs.searxng.org/admin/settings/settings_server.html), checked 2026-12-11). Settle by a test before relying on it.
- Which home box (always on? OS?) and whether slower searches are OK (asked on #151).
- Software vetting (rule 6) for SearXNG and the proxy before install.

## Research (community opinion, not official docs)
- Reddit r/selfhosted: a proxy in settings.yml works; otherwise per-user policy routing, never replace the default route ([thread](https://reddit.com/r/selfhosted/comments/1vrzn36/searxng_queries_via_wireguard_interface/)). Home behind CGNAT must dial out ([thread](https://reddit.com/r/selfhosted/comments/1qa0721/using_wireguard_vpn_behind_cgnat_to_access/)).
- [Hetzner tutorial](https://community.hetzner.com/tutorials/bypass-cgnat-with-a-wireguard-vps-relay/): VPS relay, home side keepalive.
- [SSD Nodes guide](https://www.ssdnodes.com/learn/searxng-route-engine-requests-through-a-proxy): SearXNG outgoing proxy; plain `socks5` leaves DNS on the VPS.
- [HN](https://hn.svelte.dev/item/36233187): a home exit adds latency.
- Web search "+github": no ready project for exactly this.

## Home box (2026-12-11)
The user has no always-on box yet; slower search is OK, but as fast as possible. The proxy load is tiny, so speed comes from a wired connection to the home router, not the CPU. Options sent on #151 (community opinion and reviews, not live prices):
- Used business mini PC (OptiPlex Micro, EliteDesk Mini, Lenovo Tiny), about $50-130, 8-10 W; runs AlmaLinux like the server (recommended) ([Reddit](https://reddit.com/r/selfhosted/comments/1rw8hyr/alternatives_for_raspberry_pi_5/), [Reddit](https://reddit.com/r/selfhosted/comments/1x0auhy/is_n100n150_mini_pc_still_the_way_to_go_for_an/)).
- GL.iNet travel router, OpenWrt `microsocks` package ([feed](https://git.openwrt.org/feed/packages/atom/net/microsocks?h=master)); this combination is untested by anyone found.
- New N100 mini PC, about $200, 6-8 W ([raspberry.tips](https://raspberry.tips/en/smart-home/home-assistant-hardware-2026-raspberry-pi-5-or-n100-mini-pc)).
- Raspberry Pi 5: lost its price edge ([Geerling 2026](https://www.jeffgeerling.com/blog/2026/raspberry-pi-cheaper-than-mini-pc/)).
- Also seen: [wireproxy](https://github.com/whyvl/wireproxy) (userspace WireGuard + SOCKS5; vet before use).
