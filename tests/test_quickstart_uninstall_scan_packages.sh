#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run, step 10): the vps_cis_baseline role installs the
# scanner packages it names; the quickstart Uninstall must add each one
# to the list its `sudo dnf -y remove $R` box removes.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
T=${2:-$D/modules/vps-builder/roles/vps_cis_baseline/tasks/main.yml}
f=0
bad() { echo "FAIL $1"; f=1; }
pk=$(sed -n 's/^ *name: *\[\(.*\)\] *$/\1/p' "$T" | head -1 | tr -d ',')
[ -n "$pk" ] || bad "no package list in $T"
# only the R= boxes before the remove box count (a later R= is the ssh one)
un=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} /^sudo dnf -y remove \$R/{k=0} k && /^R=/' "$Q" | tr -d "\"'")
rm_=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k && /^sudo dnf -y remove /' "$Q")
case $rm_ in *'$R'*) ;; *) bad "no 'sudo dnf -y remove \$R' box in Uninstall" ;; esac
for p in $pk; do
  case " $un " in *" $p"*) ;; *) bad "Uninstall R= boxes do not add $p" ;; esac
done
[ $f = 0 ] && echo "ok quickstart Uninstall removes the scan packages step 10 installs"
exit $f
