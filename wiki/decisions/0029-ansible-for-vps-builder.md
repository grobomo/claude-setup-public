# 0029: Ansible (distro packages only) for the VPS builder
<!-- Index: 0029: Ansible (distro packages only) for the VPS builder -->

Status: accepted 2026-12-08 (Claude decided: easy to undo, the user
put Claude in charge of approach; card claude-comms#68).
Plan: [vps-builder](../plans/vps-builder.md).

## Context
The user wants new VPSes secured to this server's standard, built
modularly so each component can be updated on its own, robust, with
the second VPS as the test bed.

## Options
A. Ansible: one role per component, tags, check/diff dry run,
   idempotent modules, CIS playbooks from the distro's
   scap-security-guide.
B. Own shell modules + runner: no new tool; we rebuild idempotency,
   check mode, templating, remote runs.
C. Third-party hardening roles (konstruktoid, dev-sec,
   ansible-lockdown): more coverage, but third-party code to vet and
   pin; community reports supply-chain worries.

## Choice: A, with no third-party roles
- Modular by design (roles + `--tags`), robust (idempotent modules,
  `--check --diff`), widely known (a stranger can read it, rule 8).
- Everything from AlmaLinux AppStream: ansible-core 2.16.19, and
  scap-security-guide 0.1.82 for CIS (same version on el9 and el10).
- Our tested safety-net scripts (SSH trial, SELinux trial) run inside
  roles; not rewritten.
- Risk: ansible-core 2.16 is old upstream; Red Hat still patches it
  in RHEL 10 (errata RHBA-2026:18368, RHSA-2026:13508). Re-check
  each quarter.
- Memory: the control node (this server, 452 MB) runs it; measure
  peak use on the first run (lesson 3).

Community opinion (Reddit; not docs): r/selfhosted threads 1qu3b5w
(most: worth it even for 1-2 servers), 1dycm16 (one firsthand: cost
more than it saved), 1trf6tu (supply-chain worry about devsec).

Update 2026-12-08 (same day, before any build): also `rhel-system-roles`
2.4.2 (AppStream): Red Hat's supported roles for sshd, firewall, selinux,
journald, auditd, sudo, timesync, logging. Our roles become thin layers
of our settings over these; still no third-party code.
