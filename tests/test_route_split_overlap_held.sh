#!/bin/bash
# Offline test for #3769: a red PR of a non-P0 card is held
# until the P0 ends: its files do not block a
# split item. Green, P0-card or no-P0: skipped.
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; echo "x" >"$T/card.txt"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
# fake board: refuses as a twin, rc=3
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
rm -rf "$T/proc"/*
sh_ board 'echo "#77"'
chmod +x "$T"/bin/*
split_with() {
  rm -rf "$T/proc"/*; : >"$T/sec.log"; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/sec.log" 2>/dev/null)
}
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]},{"number":5,"status":"Now","prio":1,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
IT='{\"title\": \"Fix Foo\", \"body\": \"Plan: edit tools/board\"}'
split_with "$IT"
run_pr() { echo "$1" >"$T/prfiles.json"; split_with "$IT"; OUT=$(cat "$T/sec.log" "$T/run.log" 2>/dev/null); }
run_pr '[{"number":55,"card":5,"red":true,"files":[{"path":"tools/board"}]}]'
chk "H1 red non-P0 PR: item filed" '[[ $OUT == *"add Fix Foo"* ]]'
chk "H2 says ignored, once" '[[ $(grep -c "overlap ignored: PR 55 held until P0 ends" "$T/run.log") == 1 ]]'
run_pr '[{"number":55,"card":5,"red":false,"files":[{"path":"tools/board"}]}]'
chk "H3 green PR: filed after it" '[[ $OUT == *"overlap with an open PR, filed after"* && $OUT != *ignored* ]]'
run_pr '[{"number":55,"card":9,"red":true,"files":[{"path":"tools/board"}]}]'
chk "H4 red PR of the P0 card: filed after" '[[ $OUT == *"overlap with an open PR, filed after"* ]]'
# H5: no active P0 (self.p0 None): the held-PR rule must not apply.
# A run with no P0 stops split runs first, so call split_make directly.
nop0() { python3 -I - "$S" >"$T/h5.log" 2>&1 <<'PY'
import sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("rcw", sys.argv[1]).load_module()
m.flag = lambda *a: None
m.start_error = lambda *a: None
m.last_message = lambda *a: '```json\n{"cards": [{"title": "Fix Foo", "body": "Plan: edit tools/board"}]}\n```'
r = m.Router.__new__(m.Router)
r.dry = True; r.p0 = None; r.making = None
r._pr_meta = {55: (5, True)}
r.cap_left = lambda *a: 5
r.open_pr_files = lambda: {55: ["tools/board"]}
r.p0_open = lambda *a: False
r.split_make([{"number": 5, "labels": []}], 9, "claude2", 1)
PY
}
nop0
chk "H5 no P0, red PR: filed after, not ignored" '[[ $(cat "$T/h5.log") == *"overlap with an open PR, filed after"* && $(cat "$T/h5.log") != *ignored* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
