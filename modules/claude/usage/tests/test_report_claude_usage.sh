#!/bin/bash
# Tests report-claude-usage.py with made-up session logs, a made-up
# limits CSV and a fake gh. No network.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/report-claude-usage.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_PROJECTS=$T/p CLAUDE_USAGE_CSV=$T/u.csv USAGE_ALERT_STATE=$T/st.json SECRETARY_DB=$T/q.db \
  GH=$T/gh TZ=UTC BODY=$T/body FGHFAIL=$T/ghfail USAGE_CACHE=$T/cache/rows.json
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/bin/sh
[ -e "$FGHFAIL" ] && exit 1
for a; do case "$a" in body=*) printf '%s\n' "$a" >> "$BODY";; esac; done
G
chmod +x "$T/gh"; mkdir -p "$T/p/proj/sub" "$T/out"
u() { printf '{"timestamp":"%s","message":{"id":"%s","usage":{"input_tokens":1,"cache_creation_input_tokens":1000,"cache_read_input_tokens":%s,"output_tokens":10}}}\n' "$1" "$2" "$3"; }
{ u 2026-12-01T10:00:00Z a 2000000; u 2026-12-01T10:00:01Z a 2000000; u 2026-12-01T11:00:00Z b 3000000; echo 'not json'; } > "$T/p/proj/s1.jsonl"
u 2026-12-02T09:00:00Z c 7000000 > "$T/p/proj/sub/agent.jsonl"
echo "1796600000,5,40.0,1796778000" > "$T/u.csv"
out=$(python3 -I "$S" "$T/out" 2>&1); rc=$?
check "1 exit 0, page + chart written" '[ $rc -eq 0 ] && [ -s "$T/out/usage.md" ] && grep -q "<svg" "$T/out/usage-chart.svg"'
check "2 same message id twice counts once" 'grep -q "^| 12-01 | 2 | 5 | 2500 |" "$T/out/usage.md"'
check "3 subfolder logs (subagents) counted" 'grep -q "^| 12-02 | 1 | 7 |" "$T/out/usage.md"'
check "4 table fits 38 columns" '[ "$(grep "^|" "$T/out/usage.md" | awk "length>38" | wc -l)" -eq 0 ]'
check "5 chart has no script" '! grep -qi "script" "$T/out/usage-chart.svg"'
out=$(python3 -I "$S" "$T/out" --alert o/r#72 2>&1); rc=$?
check "6 40%: below 50, no alert" '[ $rc -eq 0 ] && [ ! -e "$BODY" ]'
echo "1796700000,5,86.0,1796778000" >> "$T/u.csv"
out=$(python3 -I "$S" "$T/out" --alert o/r#72 2>&1); rc=$?
check "7 86%: ONE alert naming 75 (not 50 + 75)" '[ $rc -eq 0 ] && [ "$(grep -c "^body=" "$BODY")" -eq 1 ] && grep -q "passed 75%" "$BODY"'
check "7b alert starts with [L4 usage] (#434)" 'grep -q "^body=\\[L4 usage\\] Usage alert" "$BODY"'
out=$(python3 -I "$S" "$T/out" --alert o/r#72 2>&1)
check "8 run again: no second alert" '[ "$(grep -c "^body=" "$BODY")" -eq 1 ]'
echo "1796710000,5,91.0,1796778000" >> "$T/u.csv"; out=$(python3 -I "$S" "$T/out" --alert o/r#72 2>&1)
check "9 91%: one more alert (90)" '[ "$(grep -c "^body=" "$BODY")" -eq 2 ] && grep -q "passed 90%" "$BODY"'
echo "1796800000,5,80.0,1797382800" >> "$T/u.csv"; out=$(python3 -I "$S" "$T/out" --alert o/r#72 2>&1)
check "10 new week window: alerts again" '[ "$(grep -c "^body=" "$BODY")" -eq 3 ]'
echo "1796810000,5,95.0,1797382800" >> "$T/u.csv"; touch "$FGHFAIL"
out=$(python3 -I "$S" "$T/out" --alert o/r#72 2>&1); rc=$?
check "11 GitHub down: exit 1, will retry (state not saved)" '[ $rc -eq 1 ] && ! grep -q "\"sent\": 90" "$T/st.json"'
rm -f "$FGHFAIL"; out=$(python3 -I "$S" "$T/out" --alert nope 2>&1); rc=$?
check "12 bad --alert target: exit 2" '[ $rc -eq 2 ]'
out=$(python3 -I "$S" "$T/missing" 2>&1); rc=$?
check "13 missing OUT_DIR: exit 2" '[ $rc -eq 2 ]'
# Queue: item 1 given 10:00 (in 09:56) + item 2 batched into it (in
# 09:50, closed at its hand-over); item 3 given 11:00 (in 10:58); item
# 4 still open. Replies 10:00 2M, 11:00 3M -> 2000k and 3000k.
python3 - "$T/q.db" <<'Q'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("create table items(id integer primary key, created, given_at, closed_at)")
c.executemany("insert into items(created, given_at, closed_at) values (?,?,?)", [
  ("2026-12-01T09:56:00Z", "2026-12-01T10:00:00Z", "2026-12-01T10:05:00Z"),
  ("2026-12-01T09:50:00Z", None, "2026-12-01T10:00:00Z"),
  ("2026-12-01T10:58:00Z", "2026-12-01T11:00:00Z", "2026-12-01T11:01:00Z"),
  ("2026-12-01T11:30:00Z", "2026-12-01T11:31:00Z", None)])
c.commit()
Q
out=$(python3 -I "$S" "$T/out" 2>&1); rc=$?
check "14 hand-overs: batch = 1, open skipped; medians wait 6, 2500k" '[ $rc -eq 0 ] && grep -q "^| 12-01 | 2 | 6 | 2500 |" "$T/out/usage.md"'
check "15 hand-over text fits 38 columns" '[ "$(sed -n "/^## Hand-overs/,/^Weekly/{/^Weekly/!p}" "$T/out/usage.md" | awk "length>38" | wc -l)" -eq 0 ]'
rm -f "$T/q.db"; out=$(python3 -I "$S" "$T/out" 2>&1); rc=$?
check "16 no queue database: page without the section" '[ $rc -eq 0 ] && ! grep -q "Hand-overs" "$T/out/usage.md"'
# #2540: the job runs from weekly-report.timer; its old own units are gone.
M=$(dirname "$S")
J=$(python3 -I "$M/../weekly-report/run-weekly-report.py" --list | grep "^claude-usage-report")
check "17 job writes outside the live tree (#391)" '[ -n "$J" ] && ! grep -q "claude-setup/wiki" "$M/../weekly-report/run-weekly-report.py"'
check "18 job writes to the private wiki (#391)" 'grep -q "report-claude-usage.py \"\$HOME\"/claude-setup-private/wiki " "$M/../weekly-report/run-weekly-report.py"'
H=$T/home; U=$H/.config/systemd/user; mkdir -p "$U" "$T/bin"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
: > "$U/claude-usage-report.timer"; : > "$U/claude-usage-report.service"
out=$(HOME=$H PATH=$T/bin:$PATH sh "$M/../weekly-report/install-weekly-report.sh" claude-usage-report 2>&1); rc=$?
check "19 old timer not shipped, install removes it (#2540)" '[ $rc -eq 0 ] && [ ! -e "$M/claude-usage-report.timer" ] && [ ! -e "$M/claude-usage-report.service" ] && [ ! -e "$U/claude-usage-report.timer" ] && [ ! -e "$U/claude-usage-report.service" ] && [ -e "$U/weekly-report.timer" ]'
# #3242: bisect window keeps both ends: given 12:00, closed 12:05;
# replies 12:00 (1k), 12:05 (2k), 12:05:01 (4k) -> 3k, not 7k.
python3 - "$T/q.db" <<'Q'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("create table items(id integer primary key, created, given_at, closed_at)")
c.execute("insert into items(created, given_at, closed_at) values (?,?,?)",
  ("2026-12-02T11:59:00Z", "2026-12-02T12:00:00Z", "2026-12-02T12:05:00Z"))
c.commit()
Q
out=$(python3 -I - "$S" <<'W' 2>&1
import calendar, importlib.util, sys
sp = importlib.util.spec_from_file_location("r", sys.argv[1])
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
t = calendar.timegm((2026, 12, 2, 12, 0, 0))
print(m.wakes([(t, 1000), (t + 300, 2000), (t + 301, 4000)]))
W
)
check "20 hand-over window counts replies at both ends only (#3242)" '[ "$out" = "{'"'"'2026-12-02'"'"': (1, 1.0, 3.0)}" ]'
# #3244: per-log row cache keyed by path, size, mtime_ns.
C=$T/c; P=$C/p; mkdir -p "$P/x" "$C/o"; export CLAUDE_PROJECTS=$P USAGE_CACHE=$C/rows.json
rm -f "$T/q.db"; run() { out=$(python3 -I "$S" "$C/o" 2>&1); rc=$?; }
tab() { grep "^| 12-" "$C/o/usage.md"; }
{ u 2026-12-03T10:00:00Z d 1000000; u 2026-12-03T10:00:01Z d 1000000; } > "$P/x/a.jsonl"
u 2026-12-04T10:00:00Z e 2000000 > "$P/x/b.jsonl"
u 2026-12-05T10:00:00Z f 4000000 | gzip > "$P/x/g.jsonl.gz"
u 2026-12-03T11:00:00Z d 1000000 > "$P/x/dup.jsonl"
run; cp "$C/o/usage.md" "$C/first.md"; T1=$(tab)
check "21 cache file written, mode 0600" '[ $rc -eq 0 ] && [ "$(stat -c %a "$USAGE_CACHE")" = 600 ]'
# Drop the "Generated HH:MM" line: a minute can roll over between runs.
ng() { grep -v "^Generated " "$1"; }
run; check "22 second run: same usage.md" '[ "$(ng "$C/first.md")" = "$(ng "$C/o/usage.md")" ]'
check "23 id in two logs counts once (warm cache)" 'tab | grep -q "^| 12-03 | 1 | 1 |"'
check "24 .gz log is in the cache" 'grep -q "g.jsonl.gz" "$USAGE_CACHE"'
chmod 000 "$P"/x/*; run; chmod 600 "$P"/x/*
check "25 logs unreadable: same table (cache used)" '[ $rc -eq 0 ] && [ "$(tab)" = "$T1" ]'
u 2026-12-04T12:00:00Z h 3000000 >> "$P/x/b.jsonl"; run
check "26 appended reply counts" 'tab | grep -q "^| 12-04 | 2 | 5 | 2500 |"'
m=$(stat -c %Y "$P/x/b.jsonl"); sed -i 's/3000000/9000000/' "$P/x/b.jsonl"; touch -d "@$((m+5))" "$P/x/b.jsonl"; run
check "27 same size, new mtime: new numbers" 'tab | grep -q "^| 12-04 | 2 | 11 | 5500 |"'
rm "$P/x/g.jsonl.gz"; run
check "28 deleted log leaves page and cache" '! tab | grep -q "^| 12-05" && ! grep -q "g.jsonl.gz" "$USAGE_CACHE"'
T2=$(tab); echo 'not json{' > "$USAGE_CACHE"; run
check "29 bad cache: exit 0, same table" '[ $rc -eq 0 ] && [ "$(tab)" = "$T2" ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
