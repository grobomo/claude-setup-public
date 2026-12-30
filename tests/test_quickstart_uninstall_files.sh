#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run): every file a quickstart box downloads
# with `curl ... -o FILE` must be removed by an Uninstall box, or a customer
# who uninstalls keeps it (step 8 i.sh, step 10 set-up-new-vps.md).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
files=$(awk '/^## Steps/{k=1} /^## Get help/{k=0} k' "$Q" |
  grep -E '^curl .* -o ' | sed -E 's/.* -o +//; s/ .*//; s,^~/,,')
[ -n "$files" ] || bad "no curl -o box found in the steps"
un=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k && /^rm /' "$Q")
[ -n "$un" ] || bad "no rm box in Uninstall"
for p in $files; do
  case $un in *"$p"*) ;; *) bad "Uninstall does not remove $p" ;; esac
done
[ $f = 0 ] && echo "ok quickstart Uninstall removes every downloaded file"
exit $f
