#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run, step 10): every package the guide's step 5b installs
# with `dnf install` must be removed by a `dnf remove` box in the quickstart
# Uninstall, or a customer who uninstalls keeps ansible-core on the VPS.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
G=${2:-$D/wiki/howto/set-up-new-vps.md}
f=0
bad() { echo "FAIL $1"; f=1; }
pk=$(awk '/^### 5b\./{k=1;next} /^### /{k=0} k && /^    R=/' "$G" | sed -E "s/^ *R=//; s/['\"]//g")
[ -n "$pk" ] || bad "no R= package list in guide step 5b"
rm_=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k && /^sudo dnf -y remove /' "$Q")
case $rm_ in *'$R'*) ;; *) bad "no 'sudo dnf -y remove \$R' box in Uninstall" ;; esac
un=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k && /^R=/' "$Q" | head -1 | sed -E "s/^R=//; s/['\"]//g")
[ -n "$un" ] || bad "no R= package list box in Uninstall"
for p in $pk; do
  case " $un " in *" $p "*|*" $p") ;; *) bad "Uninstall does not remove package $p" ;; esac
done
[ $f = 0 ] && echo "ok quickstart Uninstall removes the packages step 5b installs"
exit $f
