#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4409: run the guide's own 5b box lines (not sudo dnf) in a temp HOME,
# then the first Check command: it must print 0. Without the sed it must
# print more than 0. Usage: bash tests/test_set_up_new_vps_5b_check.sh [GUIDE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/wiki/howto/set-up-new-vps.md}
f=0
bad() { echo "FAIL $1"; f=1; }
sec=$(awk '/^### 5b\./{p=1;next} /^### /{p=0} p' "$G")
box=$(echo "$sec" | awk '/^    /{print; b=1; next} b&&/^$/{exit}' | grep -v 'sudo dnf')
chk=$(echo "$sec" | tr '\n' ' ' | sed -n 's/.*Check: `\([^`]*\)`.*/\1/p')
[ -n "$box" ] || bad "no 5b box"
[ -n "$chk" ] || bad "no 5b Check command"
H=$(mktemp -d) || exit 1
trap 'rm -rf "$H"' EXIT
mkdir -p "$H/vb/x/modules"
cp -r "$D/modules/vps-builder" "$H/vb/x/modules/vps-builder"
run() { # $1 = box text; prints the Check count, from a fresh bash
  rm -rf "$H/.config"
  HOME=$H bash -c "$1" >/dev/null 2>&1
  HOME=$H bash -c "$chk" </dev/null 2>&1
}
out=$(run "$box")
[ "$out" = 0 ] || bad "after the sed the Check printed '$out', not 0"
out=$(run "$(echo "$box" | grep -v 'sed -i')")
case $out in ''|*[!0-9]*|0) bad "without the sed the Check printed '$out', not >0";; esac
[ "$f" = 0 ] && echo "ok 5b check"
exit "$f"
