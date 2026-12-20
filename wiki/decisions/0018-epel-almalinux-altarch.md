# 0018 EPEL via AlmaLinux's x86_64_v2 rebuild, pinned to the minor release
<!-- Index: 0018 EPEL via AlmaLinux x86_64_v2 rebuild, pinned to minor -->

Status: accepted (Claude, 2026-12-07; user: "yes add epel but follow
same practices to scan code before trusting it").

## Context
ShellCheck (local lint, instead of finding shell bugs only in CI) is
not in AlmaLinux repos; it is in EPEL. This server runs AlmaLinux's
x86_64_v2 build (CPU supports v3: avx2, bmi2, fma).

## Options
A. Fedora's epel-release (key 7D8D15CB...E37ED158, matches
   fedoraproject.org/security). Builds target v3. Repo name uses
   `${stream:+s}`; AlmaLinux sets stream=10-stream, so it resolves to
   epel-10s (CentOS Stream branch) - wrong for stable 10.2.
B. AlmaLinux's `epel-release-almalinux-altarch` (extras repo, signed
   by the AlmaLinux key we already trust; ALESCo RFC 0001, accepted).
   v2 builds, branches per minor (epel.repo.almalinux.org/10.2/).
   Its repo file also uses `${stream:+s}` -> `10s` (Kitten branch;
   RFC: "epel10 (for AlmaLinux Kitten) and epel10.x for the currently
   supported AlmaLinux/RHEL release").
C. No EPEL; lint in CI only (status quo, 3 extra CI rounds on 2026-12-07).

## Choice
B, with the epel repo pinned to the minor branch:
`baseurl=https://epel.repo.almalinux.org/$releasever_major.$releasever_minor/x86_64_v2/`
(follows minor upgrades), and `countme=0` (no usage ping). Install
only the named package (ShellCheck), nothing else from EPEL by default.

## Evidence
- Signatures: release rpm key c2a1e572 OK; ShellCheck key 35d447a6
  = AlmaLinux EPEL AltArch key; key file identical to the copy on
  repo.almalinux.org (no published fingerprint found to compare).
- Scripts: release rpm only echoes a CRB hint; ShellCheck has none.
- Community/project: AlmaLinux forum + Fedora discussion on the
  $stream issue (wiki/research links in the chat of 2026-12-07).

## Undo
`dnf remove ShellCheck epel-release-almalinux-altarch` (removes repo
file and key).
