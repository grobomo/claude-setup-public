#!/bin/sh
# Tests measure-disk.sh v2 (#2356): the "## du -xm -d1" part, with a
# fake tree under ROOT. Safe anywhere: no root, writes only in a temp
# dir. Usage: sh tests/test_measure_disk.sh
# shellcheck disable=SC2016,SC2034
set -u
[ "$(id -u)" != 0 ] || { echo "FATAL: run as a normal user (root ignores ROOT)"; exit 1; }
S=$(cd "$(dirname "$0")/.." && pwd)/measure-disk.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export ROOT="$T/root"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $(cat "$F" 2>/dev/null)"; fail=$((fail+1)); fi; }
mkdir -p "$ROOT/home/claude2/sub2" "$ROOT/home/claude3/sub3" \
  "$ROOT/var/lib/libsub" "$ROOT/var/tmp/tmpsub" "$T/elsewhere/leak"
# claude4 missing (skipped); sudo-io is a symlink (skipped)
ln -s "$T/elsewhere" "$ROOT/var/log" 2>/dev/null || true
rm -f "$ROOT/var/log"
mkdir -p "$ROOT/var/log/audit"
ln -s "$T/elsewhere" "$ROOT/var/log/sudo-io"
G=$(id -gn)
out=$(sh "$S" "$G" 2>&1); rc=$?
F=$ROOT/var/log/claude-disk/measure.txt
check "runs ok" '[ $rc = 0 ] && [ -f "$F" ]'
check "has the du -xm part" 'grep -q "^## du -xm -d1" "$F"'
M=$(sed -n '/^## du -xm -d1/,$p' "$F")
check "home claude2 subdir listed" 'printf "%s\n" "$M" | grep -q "home/claude2/sub2"'
check "home claude3 subdir listed" 'printf "%s\n" "$M" | grep -q "home/claude3/sub3"'
check "/var/lib listed" 'printf "%s\n" "$M" | grep -q "var/lib/libsub"'
check "/var/tmp listed" 'printf "%s\n" "$M" | grep -q "var/tmp/tmpsub"'
check "/var/log/audit listed" 'printf "%s\n" "$M" | grep -q "var/log/audit$"'
check "missing claude4 skipped, no error" '! printf "%s\n" "$M" | grep -q "claude4"'
check "symlink sudo-io not followed" '! printf "%s\n" "$M" | grep -q "leak\|sudo-io"'
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
