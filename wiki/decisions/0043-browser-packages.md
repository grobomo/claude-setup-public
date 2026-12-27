# 0043: Browser packages for online browsing (#187)
<!-- Index: 0043: Browser packages (#187) || superseded by 0044 -->

Status: superseded by [0044](0044-browser-container-built.md) (#3402 backlog sweep; in part where the newer record says so); was proposed (needs the user's yes on #187 before install)

## Context
#187 needs a browser Claude can drive, with the user's logins, in a container. Plan: wiki/plans/online-browsing.md.

## Options
1. Distro packages only: chromium-headless (EPEL) + python3-websockets (AppStream), driven over the DevTools protocol by our own small script.
2. Playwright from pip (bundles its own browser download).
3. browserless container image (third-party, Node.js).

## Vetting (rule 6), option 1
- Source: EPEL / AppStream, via dnf
- Maintainer: Fedora EPEL packagers / AlmaLinux (RHEL rebuild)
- Upstream: chromium.org (Google); github.com/aaugustin/websockets (active since 2013)
- Version: chromium-headless 158.0.8127.107-1.el10_3; python3-websockets 14.2-2.el10_0
- Integrity: RPM GPG signatures checked by dnf
- Permissions: runs in a rootless container; DevTools port bound inside it only
- Updates: dnf in the image; rebuild weekly or on advisories
- Track record: Chromium gets frequent security updates (fast EPEL rebuilds matter); websockets: two old CVEs, both fixed long before 14.2 (CVE-2018-1000518 DoS, fixed 5.0; CVE-2021-33880 Basic-auth timing, fixed 9.1: https://nvd.nist.gov/vuln/detail/CVE-2021-33880); none newer found

Options 2 and 3 add a non-distro supply chain (pip, npm, image registry) for features we do not need.

## Choice
Option 1 (proposed).

## Why
Fewest new parties to trust. Everything is signed distro packages, and one small script we can read and test does the logging and blocking.
