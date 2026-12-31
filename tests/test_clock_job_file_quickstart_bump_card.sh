#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4412: file-quickstart-bump-card files one card when the pin lags main, none when current or when an open card exists.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
J=$D/modules/clock/user-jobs.d/file-quickstart-bump-card
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
f=0
bad() { echo "FAIL $1"; f=1; }
G="git -C $T/w -c user.email=a@b -c user.name=t"
git init -q --bare "$T/o.git"
git init -q "$T/w"; git -C "$T/w" remote add origin "$T/o.git"
mkdir -p "$T/w/wiki/howto"
echo guide1 >"$T/w/wiki/howto/set-up-new-vps.md"
echo x >"$T/w/wiki/howto/customer-quickstart.md"
$G add -A; $G commit -qm one; $G branch -qM main; $G push -q origin main
P=$($G rev-parse HEAD)
printf 'V=%s\nW=%s\n' "${P:0:20}" "${P:20}" >"$T/w/wiki/howto/customer-quickstart.md"
$G commit -qam pin; $G push -q origin main
cat >"$T/board" <<'B'
#!/bin/bash
echo "$1|$3" >>"$ST/filed"; echo "$1" >>"$ST/open"
B
chmod +x "$T/board"
printf '#9 Other card\n' >"$T/open"; export ST=$T
# fake gh (#4473): prints the file $T/ghout
printf '#!/bin/bash\ncat "$ST/ghout"\n' >"$T/gh"; chmod +x "$T/gh"
echo '[{"name":"a","status":"completed","conclusion":"success"}]' >"$T/ghout"
run() { QP_GH=$T/gh QP_REPO=$T/w QP_BOARD=$T/board QP_LIST="cat $T/open" bash "$J" "$@"; }
n() { [ -f "$T/filed" ] && wc -l <"$T/filed" || echo 0; }
# current pin: nothing
run; [ "$(n)" = 0 ] || bad "current pin filed a card"
echo guide2 >"$T/w/wiki/howto/set-up-new-vps.md"
$G commit -qam lag; $G push -q origin main
run --dry-run >"$T/dry"; [ "$(n)" = 0 ] || bad "dry-run filed"
grep -q "set-up-new-vps.md" "$T/dry" || bad "dry-run lacks the path"
echo '[{"name":"a","status":"completed","conclusion":"failure"}]' >"$T/ghout"
run >"$T/refused"; rc=$?
[ "$rc" = 0 ] && [ "$(n)" = 0 ] || bad "red CI filed a card or failed"
grep -q "no card" "$T/refused" || bad "refusal line missing"
echo '[{"name":"a","status":"completed","conclusion":"success"}]' >"$T/ghout"
run; [ "$(n)" = 1 ] || bad "lagging pin did not file one card"
grep -q "|assign-of-1199" "$T/filed" || bad "label missing"
run; [ "$(n)" = 1 ] || bad "second run filed again"
[ $f = 0 ] && echo "ok file-quickstart-bump-card"
exit $f
