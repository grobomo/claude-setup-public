# 0103: firewall tool: firewalld, driven by one small script
<!-- Index: 0103 Firewall tool: firewalld, one small script -->

Status: accepted (card #1113, phase 2 of plans/modules.md).

## Context
The module `hardening/firewall` must "allow only what is needed (SSH)".
Decision 0019 already set the policy on this server (public zone, ssh
only) and was applied by hand. A new server needs the same, repeatably,
with a way back. The target is the RHEL family (AlmaLinux 10), where
firewalld is installed and running by default and its nftables backend
is the supported path.

## Options
1. firewalld (`firewall-cmd`). Shipped and enabled on RHEL 10; zones,
   runtime vs permanent, `--runtime-to-permanent` and `--reload` give
   a safe "try, then keep" flow. Chosen.
2. nftables rules written by hand. Most control, but it bypasses
   firewalld (which would rewrite or fight it) and has no runtime/permanent split.
3. iptables / ufw. iptables is legacy on RHEL 10; ufw is not in the RHEL
   family repos.
4. Provider (cloud) firewall. Outside the server, cannot be scripted
   from here, and does not replace a host firewall. Left to the user.

## Choice and why
firewalld. The script `manage-firewall.sh` makes the default zone allow
only `FIREWALL_ALLOW` (default `ssh`): it removes other services and
ports, records what it removed, changes the runtime first with an
automatic `firewall-cmd --reload` after 3 minutes as the way back, checks ssh is
still open, then saves with `--runtime-to-permanent`. `undo` re-adds
the recorded items. It refuses to run if ssh is not on the allowed list.
It is a module-convention script: preflight, plan, `yes`, status, undo.

Applying it on a real server needs sudo and is not done by this change.

## Sources
- RHEL 10, Configuring firewalls and packet filters: https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html-single/configuring_firewalls_and_packet_filters/index
- firewall-cmd(1): https://firewalld.org/documentation/man-pages/firewall-cmd.html
- AlmaLinux wiki, firewalld is the default firewall: https://wiki.almalinux.org/
- Decision 0019 (the policy this automates).
