#!/usr/bin/env bash
# #3776: the guide at the commit pinned in quickstart step 10 must have the
# on-VPS part (heading "## 5. Claude on the VPS itself"); else a customer
# fetches an old guide that stops before Claude runs on the VPS (#1199).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=$D/wiki/howto/customer-quickstart.md
G=wiki/howto/set-up-new-vps.md
# QP_GIT_DIR: read commits from this git dir (tools/run-mutation tests a copy
# of the tree with no history).
g() { if [ -n "${QP_GIT_DIR:-}" ]; then git --git-dir="$QP_GIT_DIR" "$@"; else git -C "$D" "$@"; fi; }
f=0
bad() { echo "FAIL $1"; f=1; }
box() { # the one-line box that follows "$1=" in step 10
  grep -m1 -x "$1=[0-9a-f]*" "$Q" | cut -d= -f2
}
V=$(box V); W=$(box W)
SHA=$V$W
[ -n "$V" ] && [ -n "$W" ] || bad "no V= or W= box in step 10"
printf '%s' "$SHA" | grep -Eq '^[0-9a-f]{40}$' || bad "V+W is not a 40-char sha: $SHA"
if [ $f = 0 ]; then
  g cat-file -e "$SHA^{commit}" 2>/dev/null ||
    g fetch -q --depth=1 origin "$SHA" 2>/dev/null
  txt=$(g show "$SHA:$G" 2>&1) || bad "cannot read $G at $SHA: $txt"
  [ $f = 0 ] && ! printf '%s\n' "$txt" | grep -q '^## 5\. Claude on the VPS itself' &&
    bad "$G at $SHA has no '## 5. Claude on the VPS itself' heading"
fi
[ $f = 0 ] && echo "ok quickstart pin $SHA has the on-VPS part"
exit $f
