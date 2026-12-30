#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run, step 8): every file step 8 puts on the VPS must be in
# its Undo line, or a customer who undoes step 8 keeps the downloaded installer.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
u=$(awk '/^### Step 8:/{k=1;next} /^### /{k=0} k && /^Undo:/' "$Q")
[ -n "$u" ] || bad "no Undo line in step 8"
for p in '~/.local/bin/claude' '~/.local/share/claude' '~/i.sh'; do
  case $u in *"$p"*) ;; *) bad "step 8 Undo does not remove $p" ;; esac
done
[ $f = 0 ] && echo "ok quickstart step 8 Undo removes what step 8 made"
exit $f
