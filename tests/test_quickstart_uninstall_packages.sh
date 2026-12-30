#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run, step 10): every package the guide's step 5b installs
# with `dnf install` must be removed by a `dnf remove` box in the quickstart
# Uninstall, or a customer who uninstalls keeps ansible-core on the VPS.
# #4284: the fixed package names of the dnf tasks in the step 10 roles must
# be removed by a step 10 Uninstall box or named on the Stays line; ~/.ansible
# the same way. Third arg: a roles dir (default: the real one), for a test copy.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
G=${2:-$D/wiki/howto/set-up-new-vps.md}
RD=${3:-$D/modules/vps-builder/roles}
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
# --- step 10 roles (#4284)
rn=$(for r in vps_updates vps_cis_baseline vps_claude_code; do
  python3 -I -c '
import re, sys
L = open(sys.argv[1]).read().splitlines()
for i, l in enumerate(L):
    if re.match(r"\s*ansible\.builtin\.dnf:\s*$", l):
        ind = len(l) - len(l.lstrip())
        for m in L[i + 1:]:
            if m.strip() and len(m) - len(m.lstrip()) <= ind:
                break
            g = re.match(r"\s*name:\s*(.*)$", m)
            if g:
                for n in re.findall(r"[A-Za-z0-9][A-Za-z0-9._+-]*|\*", g.group(1).strip("\"\x27")):
                    print(n)
' "$RD/$r/tasks/main.yml" || bad "cannot read role $r"
done)
[ -n "$rn" ] || bad "no dnf package names found in the step 10 roles"
# every name a box removes: the R= / R="$R x" lists and plain dnf remove boxes
gone=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k' "$Q" | sed -nE "s/^R=//p; s/^sudo dnf -y remove //p" | tr -d "'\"" | tr ' ' '\n')
stays=$(grep '^Stays:' "$Q")
set -f
for p in $rn; do
  [ "$p" = '*' ] && continue
  case " $(echo $gone) " in *" $p "*) continue ;; esac
  case $stays in *"\`$p\`"*) continue ;; esac
  bad "step 10 role installs $p: no Uninstall box removes it and Stays does not name it"
done
ab=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k' "$Q")
case $ab in *'rm -rf ~/.ansible'*) ;; *) case $stays in *'~/.ansible'*) ;; *) bad "the .ansible folder: no Uninstall box removes it and Stays does not name it" ;; esac ;; esac
[ $f = 0 ] && echo "ok quickstart Uninstall removes the packages step 5b and the step 10 roles install"
exit $f
