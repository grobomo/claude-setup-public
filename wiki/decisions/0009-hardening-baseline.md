# 0009 Hardening baseline: OpenSCAP CIS profile from the distro
<!-- Index: 0009 Hardening baseline: OpenSCAP CIS profile || (proposed) -->

Date: 2026-12-06. Status: proposed.

## Context

The user found a popular hardening script on GitHub, written for CentOS 7 (end of life).
Rules 6 and 7: prefer distro packages; look for existing projects before building.

## Findings (2026-12-06)

- AlmaLinux's own `appstream` repo ships `openscap-scanner` 1.4.6 and `scap-security-guide`
  0.1.82 (`dnf info`). The guide includes AlmaLinux 10 content: `ssg-almalinux10-ds.xml` and
  playbooks for CIS Server Level 1, CIS Level 2, ANSSI, BSI, E8 (`dnf repoquery -l`).
- CIS publishes an official AlmaLinux OS 10 benchmark (https://www.cisecurity.org/benchmark/almalinuxos_linux).
- Third-party: HardHat (https://github.com/SiteQ8/HardHat) claims AlmaLinux support, tested on
  RHEL 8/9 only. RHEL 10 defaults `PermitRootLogin` to `prohibit-password`
  (https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/secure-making_openssh_more_secure).

## Decision (proposed)

Use the distro's OpenSCAP content as the foundation:
1. Scan only (`oscap xccdf eval --profile cis_server_l1 ...`) and save the report.
2. Review failures; apply chosen fixes as our own script steps, each tested in a container.
3. Use the CentOS 7 script only as a checklist of ideas, after a rule-6 review.

## Watch out

- CIS Level 1 includes changes that can break things here, for example enabling SELinux
  (currently disabled; needs a relabel and reboot). Review before applying anything.
- Memory: run scans when no Claude session is active.
