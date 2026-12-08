#!/bin/bash
# Tests report-claude-usage.py with made-up session logs, a made-up
# limits CSV and a fake gh. No network.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/report-claude-usage.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_PROJECTS=$T/p CLAUDE_USAGE_CSV=$T/u.csv USAGE_ALERT_STATE=$T/st.json \
  GH=$T/gh TZ=UTC BODY=$T/body FGHFAIL=$T/ghfail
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
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
