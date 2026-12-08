#!/bin/sh
# Real test of install-podman-and-man-pages.sh: installs packages. Run as
# root in a throwaway container only (CI).
# shellcheck disable=SC2016,SC2034
set -u
[ "$(id -u)" = 0 ] || { echo "FATAL: root in a container/CI only"; exit 1; }
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ "${CI:-}" = true ] || { echo "FATAL: container/CI only"; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# containers set tsflags=nodocs: man pages would never be installed
sed -i '/^tsflags=nodocs/d' /etc/dnf/dnf.conf 2>/dev/null
dnf install -y -q sudo util-linux >/dev/null 2>&1  # util-linux: runuser (test 5)
out=$(sh "$HERE/install-podman-and-man-pages.sh" 2>&1); rc=$?
printf '%s\n' "$out" | tail -4
check "1 runs ok" '[ $rc -eq 0 ]'
check "2 podman installed" 'podman --version >/dev/null'
check "3 man page of a cited package present (sudo)" 'man -w sudo >/dev/null 2>&1'
check "4 summary printed, nothing MISSING" 'printf "%s" "$out" | grep -q "^podman: " && ! printf "%s" "$out" | grep -q MISSING'
out=$(runuser -u nobody -- sh "$HERE/install-podman-and-man-pages.sh" 2>&1); rc=$?
check "5 refuses without root" '[ $rc -eq 1 ] && printf "%s" "$out" | grep -q "Run as root"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
