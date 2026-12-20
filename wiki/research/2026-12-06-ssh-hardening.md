# Research: sshd hardening for a phone-only user (2026-12-06)
<!-- Index: sshd hardening for a phone-only user -->

Question: what to add to key-only login (drop-in
`01-key-only-login.conf`) for a single server reached only
from a phone.

## Official sources
- RHEL 10 "Make OpenSSH more secure":
  https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/secure-making_openssh_more_secure
  Put overrides in `/etc/ssh/sshd_config.d/` with a name that sorts
  before `50-redhat.conf`. Hardening crypto "reduces compatibility"
  with older clients. Root login default is `prohibit-password`.
- Crypto policy is applied to sshd by RHEL; a RH KB says sshd ignores
  Ciphers/MACs/KexAlgorithms in the main file on RHEL 9:
  https://access.redhat.com/node/7104699
- `man sshd_config` (OpenBSD upstream, https://man.openbsd.org/sshd_config):
  first obtained value wins. Upstream defaults: ClientAliveInterval 0
  (no keepalive), ClientAliveCountMax 3, MaxAuthTries 6,
  LoginGraceTime 120, MaxStartups 10:30:100, GSSAPIAuthentication no,
  X11Forwarding no, AllowAgentForwarding yes, AllowTcpForwarding yes,
  PermitUserEnvironment no.
- VERIFIED in CI (almalinux:10 package, `sshd -T`, 2026-12-06 20:55):
  gssapiauthentication=yes, maxauthtries=6, logingracetime=120,
  clientaliveinterval=0, clientalivecountmax=3,
  allowagentforwarding=yes. x11forwarding not shown (test grep bug:
  digits in the name); check in the next run.

## This server (2026-12-06)
- Main `sshd_config` (user, 2026-12-05): PermitRootLogin yes,
  PasswordAuthentication yes, AllowUsers <user>. Overridden by our
  drop-in 01 (first value wins); AllowUsers already limits logins.
- Crypto policy: `DEFAULT`. openssh-server 9.9p1.
- Drop-in folder is root-only; effective config needs `sshd -T`.

## Community opinion (Reddit; not official)
- r/selfhosted "Basic Server Hardening Steps" (303 pts, 110 comments):
  https://reddit.com/r/selfhosted/comments/nt4r8w/basic_server_hardening_steps/
  Generic checklist: keys only, no root login, firewall, fail2ban,
  auto security updates. Top comment: follow CIS benchmarks. Others:
  forward logs off-box; "think why you apply each technique".
- r/selfhosted "SSH Hardening - Is this config good enough?":
  https://reddit.com/r/selfhosted/comments/1ltk6gq/ssh_hardening_is_this_config_good_enough/
  Top advice: test with ssh-audit (standard audit, not policy audit).
  Warning (firsthand-style): do not bind ListenAddress to a VPN-only
  IP without another console path -- lock-out risk.
  One admin keeps distro defaults unless needed.
- Searches with few on-topic hits: r/linuxadmin "sshd_config hardening".

## Existing projects ("github" search)
No RHEL-specific drop-in project found. Known from memory, not yet
vetted (rule 6): ssh-audit (scanner), dev-sec ansible ssh-hardening.
We need 6 lines, so writing our own drop-in is simpler than adopting
either; ssh-audit is worth vetting as a CI check later.
