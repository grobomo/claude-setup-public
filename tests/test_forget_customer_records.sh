#!/bin/bash
# #3746: tools/forget-customer-records removes one issue's lines from the logs.
cd "$(dirname "$0")/.." || exit 1
F=tools/forget-customer-records
T=$(mktemp -d); trap 'rm -rf "$T" .fcr-test-log .fcr-test-sess' EXIT
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
A="$T/a"; B="$T/b"
mk() {
  rm -f "$A" "$B"
  for i in 'o/setup-a#7' 'o/setup-a#8' 'o/setup-a#77'; do
    tools/record-terms-acceptance --issue "$i" --log "$A" --line "I accept terms $(sed -n 's/^Version: \(v[^ ]*\).*/\1/p' wiki/legal/terms-and-risks.md)" >/dev/null
    tools/record-consent-acceptance --profile no-billing --issue "$i" --log "$B" --line "$(tools/render-consent no-billing | tail -1)" >/dev/null
  done
}
mk
$F --dry-run --issue 'o/setup-a#7' --log "$A" --log "$B" >"$T/dry" 2>&1; rc=$?
[ $rc = 0 ] && [ "$(grep -c '^removed 1 lines from' "$T/dry")" = 2 ] && ok "1 dry-run prints counts" || bad "1 dry-run counts"
cp "$A" "$T/a0"; cp "$B" "$T/b0"
$F --dry-run --issue 'o/setup-a#7' --log "$A" --log "$B" >/dev/null
cmp -s "$A" "$T/a0" && cmp -s "$B" "$T/b0" && ok "1 dry-run leaves files the same" || bad "1 dry-run changed files"
$F --issue 'o/setup-a#7' --log "$A" --log "$B" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && [ "$(grep -c "^removed 1 lines from $T/[ab]\$" "$T/out")" = 2 ] && ok "2 one removed line per log" || bad "2 output: $(cat "$T/out")"
! grep -q '"issue": "o/setup-a#7"' "$A" "$B" && grep -q '"issue": "o/setup-a#8"' "$A" && grep -q '"issue": "o/setup-a#8"' "$B" \
  && grep -q '"issue": "o/setup-a#77"' "$A" && ok "3 only #7 gone, #8 and #77 kept" || bad "3 content"
[ "$(stat -c %a "$A")" = 600 ] && [ "$(stat -c %a "$B")" = 600 ] && ok "3 mode 0600" || bad "3 mode"
compgen -G "$T/*forget*" >/dev/null && bad "3 temp left" || ok "3 no temp left"
$F --issue 'o/setup-a#7' --log "$A" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -q 'removed 0 lines' "$T/out" && ok "4 no lines: exit 0, removed 0" || bad "4 no lines"
mk; cp "$A" "$T/a0"; cp "$B" "$T/b0"; ln -s "$B" "$T/link"
$F --issue 'o/setup-a#7' --log "$A" --log "$T/link" >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && cmp -s "$A" "$T/a0" && cmp -s "$B" "$T/b0" && ok "5 symlink: exit 2, nothing changed" || bad "5 symlink"
cp "$A" .fcr-test-log
$F --issue 'o/setup-a#7' --log "$A" --log .fcr-test-log >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && cmp -s "$A" "$T/a0" && cmp -s .fcr-test-log "$T/a0" && ok "5 in repo: exit 2, nothing changed" || bad "5 in repo"
$F --issue 'bad issue!' --log "$A" >/dev/null 2>&1; [ $? = 2 ] && ok "6 bad issue exit 2" || bad "6 bad issue"
$F --log "$A" >/dev/null 2>&1; [ $? = 2 ] && ok "6 no issue exit 2" || bad "6 usage"
# 9 console session dirs (--sessions DIR --server-id ID)
S="$T/sess"; mkdir -p "$S"
mks() {
  rm -rf "$S"; mkdir -p "$S/session.1" "$S/session.2" "$S/session.3" "$S/other"
  for n in 1 2; do printf '{"action": "target ID1 203.0.113.4 h"}\n{"action": "open x"}\n' >"$S/session.$n/actions.jsonl"; done
  printf '{"action": "target ID2 203.0.113.5 h"}\n' >"$S/session.3/actions.jsonl"
  printf '{"action": "target ID1 203.0.113.4 h"}\n' >"$S/other/actions.jsonl"
}
mks
$F --sessions "$S" --server-id ID1 >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -qx "removed 2 session dirs from $S" "$T/out" && [ ! -e "$S/session.1" ] && [ ! -e "$S/session.2" ] \
  && [ -d "$S/session.3" ] && [ -d "$S/other" ] && ok "9 removes only the two ID1 dirs" || bad "9 sessions: $(cat "$T/out")"
mks
$F --dry-run --sessions "$S" --server-id ID1 >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -qx "removed 2 session dirs from $S" "$T/out" && [ -d "$S/session.1" ] && [ -d "$S/session.2" ] \
  && ok "9 dry-run: same count, nothing removed" || bad "9 dry-run"
mks; ln -s "$S/session.3" "$S/session.4"
$F --sessions "$S" --server-id ID1 >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && [ -d "$S/session.1" ] && [ -d "$S/session.2" ] && ok "9 symlinked session dir: exit 2, nothing removed" || bad "9 symlink"
mkdir -p .fcr-test-sess/session.1; cp "$S/session.1/actions.jsonl" .fcr-test-sess/session.1/
$F --sessions .fcr-test-sess --server-id ID1 >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && [ -d .fcr-test-sess/session.1 ] && ok "9 DIR in repo: exit 2, nothing removed" || bad "9 in repo"
rm -rf .fcr-test-sess
$F --sessions "$S" >/dev/null 2>&1; [ $? = 2 ] && ok "9 sessions without server-id exit 2" || bad "9 usage"
# 10 --find TEXT --in DIR lists, changes nothing (#3807)
FD="$T/find"; rm -rf "$FD"; mkdir -p "$FD/sub"
printf 'visit https://cust.example/x now\n' >"$FD/one.txt"; printf 'a\nhttps://cust.example/x\n' >"$FD/sub/two.log"; printf 'nothing\n' >"$FD/none.txt"
ln -s "$FD/one.txt" "$FD/link.txt"
cp -r "$FD" "$T/find0"
$F --find 'cust.example/x' --in "$FD" >"$T/out" 2>&1; rc=$?
[ $rc = 1 ] && grep -qx "$FD/one.txt" "$T/out" && grep -qx "$FD/sub/two.log" "$T/out" && ! grep -q none.txt "$T/out" \
  && grep -qx 'found 2 files' "$T/out" && diff -r "$FD" "$T/find0" >/dev/null && ok "10 find lists 2 files, exit 1, no change" || bad "10 find: $(cat "$T/out")"
$F --find 'zzz-no-hit' --in "$FD" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -qx 'found 0 files' "$T/out" && ok "10 no hit: found 0 files, exit 0" || bad "10 no hit"
mkdir -p .fcr-test-sess; cp "$FD/one.txt" .fcr-test-sess/
$F --find 'cust' --in .fcr-test-sess >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "10 find DIR in repo: exit 2" || bad "10 find in repo"
rm -rf .fcr-test-sess
ln -s "$FD" "$T/flink"
$F --find 'cust' --in "$T/flink" >/dev/null 2>&1; [ $? = 2 ] && ok "10 find symlink DIR: exit 2" || bad "10 find symlink"
$F --find '' --in "$FD" >/dev/null 2>&1; [ $? = 2 ] && ok "10 find empty TEXT: exit 2" || bad "10 find empty"
$F --find 'cust' >/dev/null 2>&1; [ $? = 2 ] && ok "10 find without --in: exit 2" || bad "10 find usage"
$F --find 'cust' --in "$FD" --dry-run >/dev/null 2>&1; [ $? = 2 ] && ok "10 find with other options: exit 2" || bad "10 find mix"
diff -r "$FD" "$T/find0" >/dev/null && ok "10 refusals changed nothing" || bad "10 changed"
# how-to covers every bold item of "What we keep"
items=$(awk '/^## What we keep/{f=1;next} /^## /{f=0} f' wiki/legal/terms-and-risks.md | sed -n 's/^- \*\*\([^*]*\)\*\*.*/\1/p')
[ -n "$items" ] && ok "7 found items in terms page" || bad "7 no items"
H=wiki/howto/customer-deletion-request.md
head -3 "$H" | grep -q '^<!-- Index: ' && ok "7 how-to has Index line" || bad "7 index"
while IFS= read -r it; do
  blk=$(awk -v it="- **$it**" '$0==it{f=1;next} /^- \*\*|^## /{f=0} f' "$H")
  echo "$blk" | grep -q 'Check:' && echo "$blk" | grep -q 'Undo:' && ok "7 how-to item: $it" || bad "7 how-to item: $it"
done <<<"$items"
grep -q 'tools/forget-customer-records' wiki/legal/README.md && ok "8 legal README lists tool" || bad "8 README"
grep -q 'tools/forget-customer-records.*tests/test_forget_customer_records.sh' tools/local-tests.d/forget-customer-records-1199.conf && ok "8 conf maps" || bad "8 conf"
for k in 'Action log' 'Page-text files' 'Server IPs'; do
  awk -v it="- **$k**" '$0==it{f=1;next} /^- \*\*|^## /{f=0} f' "$H" | grep -q 'forget-customer-records --find' && ok "10 how-to $k gives --find" || bad "10 how-to $k"
done
# #4542: two customers, both with setup issue number 1, in different repos
mk2() {
  rm -f "$A" "$B"
  for i in 'o/setup-x#1' 'o/setup-y#1'; do
    tools/record-terms-acceptance --issue "$i" --log "$A" --line "I accept terms $(sed -n 's/^Version: \(v[^ ]*\).*/\1/p' wiki/legal/terms-and-risks.md)" >/dev/null
    tools/record-consent-acceptance --profile no-billing --issue "$i" --log "$B" --line "$(tools/render-consent no-billing | tail -1)" >/dev/null
  done
}
mk2
[ "$(wc -l <"$A")" = 2 ] && [ "$(wc -l <"$B")" = 2 ] && ok "11 same number, two repos: a line each" || bad "11 lines"
grep '"o/setup-y#1"' "$A" >"$T/ya"; grep '"o/setup-y#1"' "$B" >"$T/yb"
$F --issue 'o/setup-x#1' --log "$A" --log "$B" >/dev/null 2>&1
! grep -q 'setup-x#1' "$A" "$B" && [ "$(cat "$A")" = "$(cat "$T/ya")" ] && [ "$(cat "$B")" = "$(cat "$T/yb")" ] \
  && ok "11 forget x keeps every line of y" || bad "11 y not kept"
for bare in '#1' 1 'REF-1' 'o/setup-x' 'o/setup-x#' 'o#1'; do
  $F --issue "$bare" --log "$A" >"$T/out" 2>&1; rc=$?
  [ $rc = 2 ] && grep -q 'OWNER/REPO#N' "$T/out" && ok "11 refused: $bare" || bad "11 refused: $bare"
done
D=wiki/howto/customer-deletion-request.md
awk '/^- \*\*Setup issue list\*\*/{f=1;next} /^- \*\*|^## /{f=0} f' "$D" >"$T/item"
grep -q 'Check:' "$T/item" && grep -q 'Undo:' "$T/item" && ok "12 list item has Check and Undo" || bad "12 item"
lf=$(grep -o '\$HOME/\.config/claude-setup/[a-z-]*\.txt' modules/clock/user-jobs-fast.d/planner-run | head -1 | sed 's|^\$HOME|~|')
[ -n "$lf" ] && grep -qF "$lf" "$T/item" && ok "12 item names the planner list file" || bad "12 list path $lf"
# 13 setup issue list (--issue-list FILE, #4677)
L="$T/list"
mkl() { rm -f "$L"; printf '# customers\no/setup-a#7 100\no/setup-a#77 101\n\no/setup-b#7 102\no/setup-a#7 103\n' >"$L"; chmod 600 "$L"; }
mkl; cp "$L" "$T/l0"
$F --dry-run --issue 'o/setup-a#7' --issue-list "$L" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -qx "removed 2 lines from $L" "$T/out" && cmp -s "$L" "$T/l0" && ok "13 dry-run: count 2, file same" || bad "13 dry-run: $(cat "$T/out")"
$F --issue 'o/setup-a#7' --issue-list "$L" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -qx "removed 2 lines from $L" "$T/out" && ok "13 removes both #7 lines" || bad "13 real: $(cat "$T/out")"
printf '# customers\no/setup-a#77 101\n\no/setup-b#7 102\n' | cmp -s - "$L" && ok "13 #77, other repo, comment, blank kept byte for byte" || bad "13 content: $(cat "$L")"
[ "$(stat -c %a "$L")" = 600 ] && ok "13 mode 0600" || bad "13 mode"
compgen -G "$L.forget.*" >/dev/null && bad "13 temp left" || ok "13 no temp left"
$F --issue 'o/setup-a#7' --issue-list "$L" >"$T/out" 2>&1
grep -qx "removed 0 lines from $L" "$T/out" && ok "13 rerun removes 0" || bad "13 rerun"
mkl; mk; $F --issue 'o/setup-a#7' --issue-list "$L" --log "$A" >"$T/out" 2>&1
[ "$(grep -c '^removed 1 lines' "$T/out")" = 1 ] && [ "$(grep -c '^removed 2 lines' "$T/out")" = 1 ] && ok "13 joins --log" || bad "13 join"
mkl; cp "$L" "$T/l0"
$F --issue-list "$L" >/dev/null 2>&1; [ $? = 2 ] && cmp -s "$L" "$T/l0" && ok "13 needs --issue" || bad "13 no issue"
$F --issue 'o/setup-a#7' --issue-list "$T/none" >/dev/null 2>&1; [ $? = 2 ] && ok "13 missing: exit 2" || bad "13 missing"
ln -s "$L" "$T/llink"; $F --issue 'o/setup-a#7' --issue-list "$T/llink" >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && cmp -s "$L" "$T/l0" && ok "13 symlink: exit 2" || bad "13 symlink"
cp "$L" .fcr-test-log; chmod 600 .fcr-test-log
$F --issue 'o/setup-a#7' --issue-list .fcr-test-log >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && cmp -s .fcr-test-log "$T/l0" && ok "13 in repo: exit 2" || bad "13 in repo"
for m in 664 622 666; do
  chmod $m "$L"; $F --issue 'o/setup-a#7' --issue-list "$L" >/dev/null 2>&1; rc=$?
  [ $rc = 2 ] && cmp -s "$L" "$T/l0" && ok "13 mode $m: exit 2, unchanged" || bad "13 mode $m"
done
chmod 600 "$L"; mk; cp "$A" "$T/a0"
$F --issue 'o/setup-a#7' --issue-list "$T/none" --log "$A" >/dev/null 2>&1
cmp -s "$A" "$T/a0" && ok "13 bad list leaves the log unchanged" || bad "13 log changed"
D=wiki/howto/customer-deletion-request.md
awk '/^- \*\*Setup issue list\*\*/{f=1;next} /^- \*\*|^## /{f=0} f' "$D" | grep -q -- '--issue-list' && ok "13 doc item uses --issue-list" || bad "13 doc"
# 14 --find reads inside gzip and tar.gz (#4749)
GD="$T/gz"; rm -rf "$GD" "$T/gsrc"; mkdir -p "$GD" "$T/gsrc/d"
echo "visit cust.example/x today" >"$T/gsrc/d/page.txt"
tar -czf "$GD/a.tar.gz" -C "$T" gsrc
echo "log cust.example/x" | gzip -c >"$GD/b.log.gz"
$F --find 'cust.example/x' --in "$GD" >"$T/out" 2>&1; rc=$?
[ $rc = 1 ] && grep -qx "$GD/a.tar.gz" "$T/out" && grep -qx "$GD/b.log.gz" "$T/out" && grep -qx 'found 2 files' "$T/out" && ok "14 tar.gz and .gz hits listed, exit 1" || bad "14 hits: $(cat "$T/out")"
rm -rf "$GD"; mkdir -p "$GD"
tar -czf "$T/full.tgz" -C "$T" gsrc; head -c 40 "$T/full.tgz" >"$GD/cut.tar.gz"
echo "nothing here" | gzip -c >"$GD/clean.gz"
$F --find 'cust.example/x' --in "$GD" >"$T/out" 2>&1; rc=$?
[ $rc = 1 ] && grep -q "^$GD/cut.tar.gz (cannot check: " "$T/out" && ! grep -q clean.gz "$T/out" && grep -qx 'found 1 files' "$T/out" && ok "14 truncated: cannot check, exit 1" || bad "14 truncated: $(cat "$T/out")"
rm -f "$GD/cut.tar.gz"
$F --find 'cust.example/x' --in "$GD" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && grep -qx 'found 0 files' "$T/out" && ok "14 .gz without the text: found 0 files, exit 0" || bad "14 clean: $(cat "$T/out")"
head -c 5000 /dev/zero | tr '\0' 'a' | gzip -c >"$GD/big.gz"
FIND_GZIP_MAX=100 $F --find 'cust.example/x' --in "$GD" >"$T/out" 2>&1; rc=$?
[ $rc = 1 ] && grep -q "^$GD/big.gz (cannot check: over the FIND_GZIP_MAX cap)" "$T/out" && ok "14 over the cap listed" || bad "14 cap: $(cat "$T/out")"
FIND_GZIP_MAX=x $F --find 'cust' --in "$GD" >/dev/null 2>&1; [ $? = 2 ] && ok "14 bad cap: exit 2" || bad "14 bad cap"
( head -c $((1048576-3)) /dev/zero | tr '\0' 'a'; printf 'NEEDLE'; echo ) | gzip -c >"$GD/edge.gz"
$F --find 'NEEDLE' --in "$GD" >"$T/out" 2>&1; grep -q "edge.gz$" "$T/out" && ok "14 text across a chunk edge found" || bad "14 edge: $(cat "$T/out")"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
