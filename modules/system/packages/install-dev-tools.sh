#!/bin/sh
# install-dev-tools.sh v1
# Installs the tools Claude needs for a fast dev loop: ShellCheck (from
# EPEL), gnupg2 and git-core (distro). Run as root (sudo). Decision 0018.
#
# EPEL source depends on the build:
#  - AlmaLinux x86_64_v2 build: AlmaLinux's EPEL rebuild
#    (epel-release-almalinux-altarch, extras repo, AlmaLinux-signed),
#    repo pinned to the minor release ($releasever_major.$releasever_minor):
#    AlmaLinux sets $stream, which would otherwise select the Kitten
#    branch (10s).
#  - other EL 10 (x86_64 v3, RHEL, Rocky...): Fedora's epel-release.
# countme=0: no weekly usage ping. Only the named packages come from EPEL.
# Undo: dnf remove ShellCheck epel-release-almalinux-altarch (or epel-release)
set -eu
[ "$(id -u)" = 0 ] || { echo "Run as root: sudo sh $0"; exit 1; }
command -v dnf >/dev/null 2>&1 || { echo "dnf not found: EL 10 only"; exit 1; }
R=/etc/yum.repos.d/epel.repo

# FORCE_ALTARCH=1: take the v2 path anyway (CI: no x86_64_v2 image exists)
if [ "${FORCE_ALTARCH:-}" = 1 ] || rpm -q almalinux-release 2>/dev/null | grep -q x86_64_v2; then
  dnf install -y -q epel-release-almalinux-altarch
  # pin to the minor branch (baseurl lines use $releasever${stream:+s});
  # the $ signs are literal dnf variables, not shell ones
  # shellcheck disable=SC2016
  sed -i 's|/\$releasever\${stream:+s}/|/$releasever_major.$releasever_minor/|' "$R"
else
  dnf install -y -q epel-release
fi
sed -i 's/^countme=1/countme=0/' "$R"
grep -q '^gpgcheck=1' "$R" || { echo "epel.repo has no gpgcheck=1: stopping"; exit 1; }

dnf install -y -q ShellCheck gnupg2 git-core
echo "---"
for p in ShellCheck gnupg2 git-core; do rpm -q "$p"; done
shellcheck --version | sed -n 2p
grep -m1 '^baseurl\|^metalink' "$R"
