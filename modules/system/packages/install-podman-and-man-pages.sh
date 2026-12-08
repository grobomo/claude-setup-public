#!/bin/sh
# install-podman-and-man-pages.sh v1 (card #38, plan install-prereqs.md)
# Installs podman (test other distros in containers, rule 8) and the
# man pages a minimal image leaves out (decision 0003), then reinstalls
# the packages whose man pages we cite (the minimal image stripped them).
# Distro repos only. Run as root (sudo), with Claude stopped on small
# servers (dnf needs the RAM): maintenance job `prereqs`.
# Undo: dnf remove podman man-pages
set -eu
[ "$(id -u)" = 0 ] || { echo "Run as root: sudo sh $0"; exit 1; }
command -v dnf >/dev/null 2>&1 || { echo "dnf not found: EL only"; exit 1; }
dnf install -y -q podman man-db man-pages
# Only those installed here (a container may lack some): reinstall
# brings back their man pages.
CITED="openssh-server openssh-clients sudo systemd util-linux"
have=""
for p in $CITED; do rpm -q "$p" >/dev/null 2>&1 && have="$have $p"; done
# shellcheck disable=SC2086
[ -z "$have" ] || dnf reinstall -y -q $have
echo "podman: $(podman --version 2>/dev/null || echo MISSING)"
echo "man pages: $(man -w sudo 2>/dev/null || echo MISSING)"
