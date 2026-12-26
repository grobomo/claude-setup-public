#!/bin/bash
# Readers of ~/.claude/projects give the same result for X.jsonl and
# X.jsonl.gz (#1045: clean-claude-scratch.py gzips old transcripts).
# Each reader runs on a plain copy and a gzipped copy of the same data.
# shellcheck disable=SC2016,SC2034
R=$(cd "$(dirname "$0")/../../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
u() { printf '{"timestamp":"%s","message":{"id":"%s","model":"claude-sonnet-5-5","usage":{"input_tokens":1,"cache_creation_input_tokens":1000,"cache_read_input_tokens":%s,"output_tokens":10}}}\n' "$1" "$2" "$3"; }
mkdir -p "$T/plain/proj" "$T/gz/proj" "$T/o1" "$T/o2"
{ u 2026-12-01T10:00:00Z a 2000000; u 2026-12-01T11:00:00Z b 3000000; } > "$T/plain/proj/s1.jsonl"
cp "$T/plain/proj/s1.jsonl" "$T/gz/proj/s1.jsonl"; gzip "$T/gz/proj/s1.jsonl"
export USAGE_CACHE=$T/rows.json TZ=UTC SECRETARY_DB=$T/q.db USAGE_ALERT_STATE=$T/st.json CLAUDE_USAGE_CSV=$T/u.csv
echo "1796600000,5,40.0,1796778000" > "$T/u.csv"

CLAUDE_PROJECTS=$T/plain python3 -I "$R/modules/claude/usage/report-claude-usage.py" "$T/o1" >/dev/null 2>&1
CLAUDE_PROJECTS=$T/gz python3 -I "$R/modules/claude/usage/report-claude-usage.py" "$T/o2" >/dev/null 2>&1
check "1 usage report: gz gives the same page" \
  'grep -q "^| 12-01 | 2 | 5 |" "$T/o2/usage.md" && cmp -s "$T/o1/usage.md" "$T/o2/usage.md"'

d=$T/plain/p/x/s/subagents; mkdir -p "$d"; echo '{"agentType":"web-fetch"}' > "$d/a.meta.json"
echo '{"message":{"model":"claude-haiku-5-5"}}' > "$d/a.jsonl"
d2=$T/gz/p/x/s/subagents; mkdir -p "$d2"; cp "$d/a.meta.json" "$d2/"
gzip -c "$d/a.jsonl" > "$d2/a.jsonl.gz"
out1=$(python3 -I "$R/tools/report-subagent-models" "$T/plain/p" 2>&1)
out2=$(python3 -I "$R/tools/report-subagent-models" "$T/gz/p" 2>&1)
check "2 subagent models: gz gives the same report" \
  '[ "$out1" = "$out2" ] && echo "$out2" | grep -q "web-fetch claude-haiku-5-5 1"'

printf '%s\n' '{"type":"user","timestamp":"2026-12-06T10:00:00Z","message":{"content":"please build the parser"}}' \
  '{"type":"assistant","timestamp":"2026-12-06T10:01:00Z","message":{"content":[{"type":"text","text":"On it."}]}}' > "$T/s.jsonl"
echo '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"t","name":"Bash","input":{"command":"ls"}}]}}' >> "$T/s.jsonl"
gzip -c "$T/s.jsonl" > "$T/s.jsonl.gz"
python3 -I "$R/modules/claude/continuous-work/write-session-state.py" --transcript "$T/s.jsonl" --out "$T/st1.md" >/dev/null 2>&1
python3 -I "$R/modules/claude/continuous-work/write-session-state.py" --transcript "$T/s.jsonl.gz" --out "$T/st2.md" >/dev/null 2>&1
check "3 session state: gz transcript gives the same body" \
  'grep -q "please build the parser" "$T/st2.md" && [ "$(sed 1,2d "$T/st1.md")" = "$(sed 1,2d "$T/st2.md")" ]'
mkdir -p "$T/home/.claude/projects/-w"
cp "$T/s.jsonl.gz" "$T/home/.claude/projects/-w/old.jsonl.gz"
HOME=$T/home CLAUDE_PROJECT_DIR=/w python3 -I "$R/modules/claude/continuous-work/write-session-state.py" --out "$T/st3.md" >/dev/null 2>&1
check "4 session state: finds the newest transcript when only .gz exists" 'grep -q "please build the parser" "$T/st3.md"'

python3 -I "$R/modules/essence-tests/compare-claude-runs" --json "$T/s.jsonl" > "$T/c1" 2>&1
python3 -I "$R/modules/essence-tests/compare-claude-runs" --json "$T/s.jsonl.gz" > "$T/c2" 2>&1
check "5 compare-claude-runs: gz gives the same output" '[ -s "$T/c2" ] && ! grep -q "no tool calls" "$T/c2" && [ "$(sed "s/s.jsonl[.gz]*//g" "$T/c1")" = "$(sed "s/s.jsonl[.gz]*//g" "$T/c2")" ]'
echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
