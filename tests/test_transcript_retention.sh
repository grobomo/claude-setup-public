#!/bin/bash
# Hermetic: fake HOME under a temp dir; no real ~/.claude touched (#4150).
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2015  # ok/bad always return 0
set -u
cd "$(dirname "$0")/.." || exit 1
S=modules/claude/claude-user/set-transcript-retention.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
P=$T/h/.claude/projects/proj; mkdir -p "$P"
touch -d '30 days ago' "$P/old.jsonl.gz" "$P/old2.jsonl.gz"
touch -d '1 day ago' "$P/new.jsonl.gz"
touch -d '30 days ago' "$P/keep.jsonl"
sh "$S" "$T/h" >/dev/null && ok || bad rc
v=$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['cleanupPeriodDays'])" "$T/h/.claude/settings.json")
[ "$v" = 7 ] && ok || bad "cleanupPeriodDays=$v"
[ ! -e "$P/old.jsonl.gz" ] && [ ! -e "$P/old2.jsonl.gz" ] && ok || bad "old gz kept"
[ -e "$P/new.jsonl.gz" ] && ok || bad "new gz deleted"
[ -e "$P/keep.jsonl" ] && ok || bad ".jsonl is Claude's job, must stay"
# owner value kept, other keys kept
echo '{"cleanupPeriodDays": 3, "theme": "dark"}' > "$T/h/.claude/settings.json"
sh "$S" "$T/h" >/dev/null && ok || bad rc2
grep -q '"cleanupPeriodDays": 3' "$T/h/.claude/settings.json" && ok || bad "owner value overwritten"
# bad JSON left alone, exit 1
echo '{bad' > "$T/h/.claude/settings.json"
sh "$S" "$T/h" >/dev/null; [ $? = 1 ] && ok || bad "bad json rc"
[ "$(cat "$T/h/.claude/settings.json")" = '{bad' ] && ok || bad "bad json changed"
TRANSCRIPT_DAYS=0 sh "$S" "$T/h" >/dev/null 2>&1; [ $? = 2 ] && ok || bad "days 0 rc"
echo "transcript-retention: $pass ok, $fail failed"
[ "$fail" = 0 ]
