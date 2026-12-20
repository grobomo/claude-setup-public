# 0019: firewall: public zone allows ssh only
<!-- Index: 0019 Firewall: public zone allows ssh only -->

Status: accepted (Claude, 2026-12-06 21:05 CST; user put Claude in
charge of approach). Card #16.

## Context (checked on the server)
- firewalld 2.4.3 is active; nftables backend. Default zone `public`
  (shipped file /usr/lib/firewalld/zones/public.xml) allows: ssh,
  dhcpv6-client, cockpit.
- Listening sockets (/proc/net): sshd on 0.0.0.0:22 and [::]:22; chronyd
  and Claude Code on localhost only.
- cockpit and cockpit-ws are not installed; NetworkManager ipv6.method
  is `ignore`, so no DHCPv6 is used.

## Options
1. Leave as is: exposure is ssh only today, but cockpit/dhcpv6 holes
   open up if those get installed/enabled later.
2. Remove cockpit + dhcpv6-client: zone matches what is used. Chosen.
3. Also LogDenied=unicast: shows scans, but noisy on an internet host
   and reloads the firewall. Deferred until the persistent journal
   (#13) has run a while; revisit with the logging card (#7).
4. Provider/cloud firewall: unknown; user question on card #16.

## How (sudo window, runtime first)
`systemd-run --on-active=180 firewall-cmd --reload` as an automatic
undo; `firewall-cmd --zone=public --remove-service=cockpit
--remove-service=dhcpv6-client` (runtime); check `--list-all` still
shows ssh and the SSH session is alive; then `--runtime-to-permanent`
and stop the undo timer. ssh's rule is never touched.

## Sources
- RHEL 10, Configuring firewalls and packet filters: https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html-single/configuring_firewalls_and_packet_filters/index
- firewall-cmd(1): https://firewalld.org/documentation/man-pages/firewall-cmd.html
- firewalld.conf (LogDenied default off): https://firewalld.org/documentation/configuration/firewalld-conf
