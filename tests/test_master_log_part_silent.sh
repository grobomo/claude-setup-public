#!/bin/bash
# shellcheck disable=SC2015,SC2016 # ok() never fails; sed reads a literal $here
# #2967: check-silent-parts writes one level 2 guard.part-silent line
# per part with no master-log line in 7 days; quiet-ok parts
# ("expected") and parts with recent lines (live or .1) give none; a
# missing or unreadable log exits 2 with no line.
# #2992: a level 2+ line with no rule (repeat: its "of" kind) gives one
# guard.unruled line per part and kind; a ruled kind gives none.
set -u
cd "$(dirname "$0")/.." || exit 1
TOOL=modules/monitoring/master-log-part-silent/check-silent-parts.py
fail=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
R=$T/repo
mkdir -p "$R/modules/pain/master-log-rules" "$R/modules/x/tests"
r() { echo "{\"part\":\"$1\",\"rules\":[{\"kind\":\"$1.k\",\"level\":1$2}]}"; }
r fresh "" > "$R/modules/pain/master-log-rules/fresh.json"
r stale "" > "$R/modules/pain/master-log-rules/stale.json"
r quiet ',"expected":true' > "$R/modules/pain/master-log-rules/quiet.json"
r rotated "" > "$R/modules/pain/master-log-rules/rotated.json"
r ruled "" > "$R/modules/pain/master-log-rules/ruled.json"
echo "ExecStart=-tools/master-log add wpart w.failed 1 s 'x'" > "$R/modules/x/x.service"
echo "tools/master-log add testonly t 1 s x" > "$R/modules/x/tests/t.sh"
export MASTER_LOG_JOURNAL=0
export MASTER_LOG_NOW=1798761600 # 2027-01-01T00:00:00Z
L=$T/log
mkdir -p "$L"
line() { echo "{\"ts\":\"$1\",\"part\":\"$2\",\"kind\":\"$2.k\",\"level\":1}"; }
{ line 2026-12-30T10:00:00Z fresh; line 2026-12-20T10:00:00Z stale; } > "$L/master.jsonl"
line 2026-12-29T10:00:00Z rotated > "$L/master.jsonl.1"
hl() { echo "{\"ts\":\"2026-12-30T11:00:00Z\",\"part\":\"$1\",\"kind\":\"$2\",\"level\":2$3}"; }
{ hl nofile x.bad ""; hl nofile x.bad ""; hl ruled ruled.k ""
  hl ruled ruled.other ""; hl ruled repeat ',"of":"ruled.k"'
  hl rep repeat ',"of":"rep.of"'; hl old x.old ',"level":1'
} >> "$L/master.jsonl"
run() { MASTER_LOG_DIR=$1 python3 -I "$TOOL" --repo "$R"; }
out=$(run "$L" 2>&1); rc=$?
[ $rc = 0 ] && ok "exit 0" || bad "exit $rc: $out"
g() { grep '"guard.part-silent"' "$L/master.jsonl"; }
n=$(g | wc -l)
[ "$n" = 2 ] && ok "two silent lines" || bad "want 2 lines, got $n"
for p in stale wpart; do
  c=$(g | grep -c "\"subject\": *\"$p\"")
  [ "$c" = 1 ] && ok "$p flagged once" || bad "$p: $c lines"
done
lv=$(g | grep -c '"level": *2')
[ "$lv" = 2 ] && ok "level 2" || bad "level: $(g)"
u() { grep '"guard.unruled"' "$L/master.jsonl"; }
n=$(u | wc -l)
[ "$n" = 3 ] && ok "three unruled lines" || bad "unruled: $(u)"
for sj in "nofile x.bad" "ruled ruled.other" "rep rep.of"; do
  c=$(u | grep -c "\"subject\": *\"$sj\"")
  [ "$c" = 1 ] && ok "unruled: $sj" || bad "unruled $sj: $c"
done
u | grep -q '"subject": *"ruled ruled.k"' && bad "ruled kind flagged" || ok "ruled kind not flagged"
for p in fresh quiet rotated testonly; do
  if g | grep -q "\"subject\": *\"$p\""; then bad "$p flagged"
  else ok "$p not flagged"; fi
done
M=$T/missing
out=$(run "$M" 2>&1); rc=$?
[ $rc = 2 ] && ok "missing log exits 2" || bad "missing: rc $rc"
echo "$out" | grep -q "cannot read the master log" && ok "clear error" || bad "msg: $out"
[ -e "$M/master.jsonl" ] && bad "missing: line written" || ok "missing: no line"
U=$T/unread
mkdir -p "$U/master.jsonl"
out=$(run "$U" 2>&1); rc=$?
[ $rc = 2 ] && ok "unreadable log exits 2" || bad "unreadable: rc $rc"
[ -z "$(ls "$U/master.jsonl")" ] && ok "unreadable: no line" || bad "unreadable: wrote"
J=modules/clock/user-jobs.d/check-silent-parts
jt=$(sed -n 's|^tool="$here/\(.*\)"$|\1|p' "$J")
[ -f "modules/clock/user-jobs.d/$jt" ] && ok "job runs the tool" || bad "job tool path: $jt"
# #3489: the repo rules files mark the quiet-when-healthy parts
# expected (one flag each); review-agent and social-secretary write
# often, so they stay unmarked and are still named when silent.
E=$T/empty
mkdir -p "$E"; : > "$E/master.jsonl"
out=$(MASTER_LOG_DIR=$E python3 -I "$TOOL" --repo . --dry-run 2>&1)
for p in agent-firewall hardening maintenance private-ca totp vps-builder; do
  echo "$out" | grep -qx "silent: $p" && bad "$p named silent" || ok "$p expected"
  c=$(grep -o '"expected": *true' "modules/pain/master-log-rules/$p.json" | wc -l)
  [ "$c" = 1 ] && ok "$p one expected flag" || bad "$p: $c flags"
done
for p in review-agent social-secretary; do
  echo "$out" | grep -qx "silent: $p" && ok "$p still named" || bad "$p not named"
done
exit $fail
