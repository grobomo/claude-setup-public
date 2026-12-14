#!/bin/bash
# Tests install-subagent-models.sh and tools/report-subagent-models.
# shellcheck disable=SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/install-subagent-models.sh
R=$D/../../../tools/report-subagent-models
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mk() { # name type model-in-meta|- model-in-jsonl|-
  d=$T/p/x/s/subagents; mkdir -p "$d"
  if [ "$3" = - ]; then echo "{\"agentType\":\"$2\"}" > "$d/$1.meta.json"
  else echo "{\"agentType\":\"$2\",\"model\":\"$3\"}" > "$d/$1.meta.json"; fi
  [ "$4" = - ] || echo "{\"message\":{\"model\":\"$4\"}}" > "$d/$1.jsonl"
}
export CLAUDE_DIR=$T/c
echo '{"env":{"X":"1"}}' > /dev/null; mkdir -p "$T/c"; echo '{"env":{"X":"1"}}' > "$T/c/settings.json"
out=$(sh "$I" 2>&1); rc=$?
check "1 install: agent, env set, other env kept" '[ $rc -eq 0 ] && grep -q "model: haiku" "$T/c/agents/scan-files.md" && grep -q sonnet "$T/c/settings.json" && grep -q "\"X\"" "$T/c/settings.json"'
out=$(sh "$I" 2>&1); rc=$?
check "2 re-run: already" '[ $rc -eq 0 ] && [[ "$out" == *"already sonnet"* ]]'
echo '{"env":{"CLAUDE_CODE_SUBAGENT_MODEL":"opus"}}' > "$T/c/settings.json"
out=$(sh "$I" 2>&1); rc=$?
check "3 different value refused" '[ $rc -eq 1 ] && grep -q opus "$T/c/settings.json"'
mk a web-fetch - claude-haiku-5-5; mk b general-purpose claude-sonnet-5-5 -
out=$(python3 -I "$R" "$T/p" 2>&1); rc=$?
check "4 good files: exit 0, tally" '[ $rc -eq 0 ] && [[ "$out" == *"web-fetch claude-haiku-5-5 1"* ]]'
mk c general-purpose - claude-opus-5-5
out=$(python3 -I "$R" "$T/p" 2>&1); rc=$?
check "5 Opus flagged" '[ $rc -eq 1 ] && [[ "$out" == *"FLAG OPUS: general-purpose"* ]]'
rm "$T"/p/x/s/subagents/c.*; mk d web-fetch claude-sonnet-5-5 -
out=$(python3 -I "$R" "$T/p" 2>&1); rc=$?
check "6 rule break flagged" '[ $rc -eq 1 ] && [[ "$out" == *"FLAG RULE: web-fetch should be haiku"* ]]'
rm "$T"/p/x/s/subagents/d.*
mkdir -p "$T/q/x/s/subagents"; echo 'junk' > "$T/q/x/s/subagents/e.meta.json"
out=$(python3 -I "$R" "$T/q" 2>&1); rc=$?
check "7 only unreadable files: loud error" '[ $rc -eq 2 ] && [[ "$out" == *"none readable"* ]]'
mk a2 web-fetch - claude-haiku-5-5; : > "$T/p/x/s/subagents/b2.meta.json"
printf '          ' > "$T/p/x/s/subagents/b2.meta.json"
out=$(python3 -I "$R" "$T/p" 2>&1); rc=$?
check "7b blank meta beside good one: flagged, rest reported" '[ $rc -eq 1 ] && [[ "$out" == *"FLAG UNREADABLE: b2.meta.json"* ]] && [[ "$out" == *"web-fetch claude-haiku-5-5"* ]]'
rm "$T"/p/x/s/subagents/a2.* "$T"/p/x/s/subagents/b2.*; rm -r "$T/q"
mkdir -p "$T/q/x/s/subagents"; echo '{"agentType":"Plan"}' > "$T/q/x/s/subagents/f.meta.json"
out=$(python3 -I "$R" "$T/q" 2>&1); rc=$?
check "8 no model anywhere: error" '[ $rc -eq 2 ]'
rm -r "$T/q"; touch -d '3 days ago' "$T"/p/x/s/subagents/a.meta.json
mk g Plan - claude-opus-5-5; touch -d '3 days ago' "$T"/p/x/s/subagents/g.meta.json
out=$(python3 -I "$R" "$T/p" 2>&1); rc=$?
check "9 old files ignored" '[ $rc -eq 0 ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
