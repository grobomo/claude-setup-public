# 0016 sshd hardening: second drop-in, keep the crypto policy
<!-- Index: 0016 sshd hardening: second drop-in, keep crypto policy -->

Status: accepted (Claude, 2026-12-06; user put Claude in charge of
approach). Applied by the user with sudo, with a rollback trial.

## Context
Key-only login is on (drop-in 01). Todo asked about GSSAPI,
MaxAuthTries, keepalive, AllowUsers, algorithms. The user uses only
a phone; SSH drops are common. Research:
[2026-12-06-ssh-hardening](../research/2026-12-06-ssh-hardening.md).

## Options
A. Keep distro defaults (one admin's habit on Reddit).
B. Small drop-in with settings that have a clear reason (chosen).
C. Full override incl. algorithms (dev-sec / ssh-audit "policy").

## Choice: B, file `02-hardening.conf`
    ClientAliveInterval 60    # dead links dropped after ~3 min;
    ClientAliveCountMax 3     # also keeps phone NAT paths alive
    MaxAuthTries 3            # keys only; 3 is plenty
    LoginGraceTime 30
    GSSAPIAuthentication no   # no Kerberos/keytab here
    X11Forwarding no          # no GUI on server or phone
    AllowAgentForwarding no   # ASSUMED unused; user to confirm
AllowUsers: opt-in variable in the module (the user already set it
by hand); never a default, wrong user = lock-out.

## Not chosen, why
- Algorithms: keep RHEL crypto policy DEFAULT. Red Hat manages it
  and warns overrides cut client compatibility; phone SSH apps vary.
- AllowTcpForwarding: keep (port forwards may be the phone's way to
  reach web UIs later). Revisit with the firewall.
- Port change / fail2ban: noise reduction only with key-only login;
  decide with the firewall item.

## Checks
- Risk: MaxAuthTries counts every key the client OFFERS. A phone
  app with >3 keys can be refused before the right one. Trial covers
  it; fix = IdentitiesOnly / IdentityFile on the client side.
- `sshd -t` before reload; rollback timer (same as module v2).
- `sshd -T` shows each value; new SSH login works from the phone.
- CI: container test that the drop-in parses and wins over 50-*.
