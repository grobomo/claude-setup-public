#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4451: run the guide's own 5a box (fetch the builder) against a local
# tarball, so a guide edit that breaks the fetch or the ~/vb folder
# layout fails here, not on a customer's box. A file:// URL stands in
# for codeload (no network). The tarball holds the vps-builder and
# hardening modules of the tree under test in claude-setup-public-SHA/,
# the shape of a codeload tarball. Asserts: the 5a Check, the 5b folder
# glob (one folder with site.yml, inventory.local.example.yml, and
# modules/hardening next to vps-builder), then the 5a Undo.
# Usage: bash tests/test_set_up_new_vps_5a_fetch.sh [GUIDE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/wiki/howto/set-up-new-vps.md}
Q=$D/wiki/howto/customer-quickstart.md
f=0
bad() { echo "FAIL $1"; f=1; }
sec=$(awk '/^### 5a\./{p=1;next} /^### /{p=0} p' "$G")
box=$(echo "$sec" | awk '/^    /{print; b=1; next} b&&/^$/{exit}')
chk=$(echo "$sec" | tr '\n' ' ' | sed -n 's/.*Check: `\([^`]*\)`.*/\1/p')
undo=$(echo "$sec" | tr '\n' ' ' | sed -n 's/.*Undo: `\([^`]*\)`.*/\1/p')
[ -n "$box" ] || bad "no 5a box"
[ -n "$chk" ] || bad "no 5a Check command"
[ -n "$undo" ] || bad "no 5a Undo command"
# the pin: the V and W boxes of the quickstart, joined
pin() { awk -v k="$1=" 'index($0,k)==1{sub(/^[A-Z]=/,""); print; exit}' "$Q"; }
V=$(pin V)$(pin W)
case $V in *[!0-9a-f]*|'') bad "pin '$V' is not hex"; V=0000;; esac
[ "$f" = 0 ] || exit 1
H=$(mktemp -d) || exit 1
trap 'rm -rf "$H"' EXIT
T=claude-setup-public-$V
mkdir -p "$H/src/$T/modules" "$H/srv/owner/claude-setup-public/tar.gz" "$H/home"
for m in vps-builder hardening; do cp -r "$D/modules/$m" "$H/src/$T/modules/$m"; done
tar -czf "$H/srv/owner/claude-setup-public/tar.gz/$V" -C "$H/src" "$T"
# fill the guide's placeholders the way Claude does
box=$(echo "$box" | sed "s|^ *||; s|^V=.*|V=$V|; s|^A=.*|A=file://$H/srv|; s|^B=.*|B=owner/claude-setup-public|")
run() { HOME=$H/home bash -c "$1" </dev/null 2>&1; }
out=$(run "$box") || bad "5a box failed: $out"
ls=$(run "$chk")
echo "$ls" | grep -qx "$V" || bad "Check: ls ~/vb does not show the file $V"
[ "$(echo "$ls" | grep -vcx "$V")" = 1 ] || bad "Check: not exactly one directory besides $V: $ls"
# the 5b glob: cd ~/vb/*/modules/vps-builder
g=$(cd "$H/home" && ls -d vb/*/modules/vps-builder 2>/dev/null)
[ "$(echo "$g" | grep -c .)" = 1 ] || bad "5b glob names '$g', not exactly one folder"
for x in site.yml inventory.local.example.yml; do
  [ -f "$H/home/$g/$x" ] || bad "5b folder lacks $x"
done
[ -d "$H/home/$g/../hardening" ] || bad "modules/hardening is not next to vps-builder"
run "$undo" >/dev/null
[ ! -e "$H/home/vb" ] || bad "Undo left ~/vb"
[ "$f" = 0 ] && echo "ok 5a fetch"
exit "$f"
