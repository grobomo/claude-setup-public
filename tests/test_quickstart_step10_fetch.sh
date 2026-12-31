#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4452: quickstart step 10 downloads the guide from the pinned
# commit. Run the A, B, V, W, G, H boxes and the curl box on a local
# copy (file:// for A), then the Uninstall box that removes it.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
GUIDE=${2:-$D/wiki/howto/set-up-new-vps.md}
f=0
bad() { echo "FAIL $1"; f=1; }
T=$(mktemp -d) && trap 'rm -rf "$T"' EXIT
s10=$(awk '/^### /{k=($0 ~ /^### Step 10:/);next} /^## /{k=0} k' "$Q")
blk=$(echo "$s10" | awk '/^```/{b=!b;next} b')
un=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k' "$Q" |
  awk '/^```/{b=!b;next} b' | grep -m1 '^rm -f .*set-up-new-vps.md')
[ -n "$un" ] || bad "no Uninstall box that removes the guide"
dl=$(echo "$blk" | grep -m1 '^curl .*set-up-new-vps.md')
[ -n "$dl" ] || bad "no download box in step 10"
V=$(echo "$blk" | grep -m1 '^V=' | cut -d= -f2)
W=$(echo "$blk" | grep -m1 '^W=' | cut -d= -f2)
S=$T/srv/owner/claude-setup-public/$V$W/wiki/howto
mkdir -p "$S" "$T/home"
cp "$GUIDE" "$S/set-up-new-vps.md"
{
  for v in A B V W G H; do
    echo "$blk" | grep -m1 "^$v=" || bad "no $v= box in step 10"
  done
  echo "$dl"
} | sed -e "s|^A=.*|A=file://$T/srv|" -e 's|^B=OWNER/|B=owner/|' >"$T/run.sh"
HOME=$T/home bash "$T/run.sh" || bad "boxes did not run"
cmp -s "$GUIDE" "$T/home/set-up-new-vps.md" || bad "downloaded guide differs from staged"
grep -q '^## 5\. ' "$T/home/set-up-new-vps.md" || bad "guide lacks the part 5 heading"
HOME=$T/home bash -c "$un" || bad "uninstall box failed"
[ ! -e "$T/home/set-up-new-vps.md" ] || bad "guide still there after uninstall"
[ $f = 0 ] && echo "ok step 10 fetches the guide and uninstall removes it"
exit $f
