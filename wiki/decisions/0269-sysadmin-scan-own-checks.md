# 0269: Daily sysadmin scan: ten small own checks, not Lynis
<!-- Index: 0269 Sysadmin scan: own small checks in the security runner, not Lynis || #3972 #1728 -->
Topics: security monitoring

Status: accepted.

## Context

The user wants a daily sysadmin scan per VPS (#1728). This card (#3972) covers the non-root checks only. Root-only reads come later.

## Options

1. Lynis (GPLv3 shell audit, 300+ tests, upstream-maintained). Community and docs say it is the usual tool, run as root with a custom profile and a small wrapper (Linux Magazine "Security audits with Lynis"; linux-audit.com "CAATTs for Linux: Lynis"; github.com CISOfy/lynis). Caveats seen there: wrong answers on uncommon distros, scores not comparable across versions. Third-party code would need a full rule 6 vet and a pinned version; most of its value needs root, which this card excludes.
2. Ten small own checks (this change): one `check-*.sh` per item, about 10 lines each, no third-party code, so no new supply-chain surface. Reuses the ssh baseline in modules/hardening/ssh.

## Choice

Option 2 now. Revisit Lynis when the root-only card lands: it may fit there (vet first). Reddit: asked via broker (no access here); community opinion above is web search only, not Reddit.

## Why

Smallest correct step; each check is testable with a fixture; nothing to vet or pin. One card per "HOST: CHECK" key (state file), jobs run inside the existing runner (one lock, daily timer), a broken check does not stop the others.
