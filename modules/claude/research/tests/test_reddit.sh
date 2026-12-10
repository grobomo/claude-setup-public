#!/bin/bash
# Tests for the reddit wrapper and install-research.sh. Fake HOME with a
# fake reader (no network, never Reddit).
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd); W=${1:-$D/reddit}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
H=$T/h; RD=$H/projects/reddit-reader; mkdir -p "$RD/.venv/bin" "$RD/scripts"
# fake python: logs each call; prints a block message if $T/block exists
printf '#!/bin/sh\necho call >> %s/calls\nif [ -e %s/block ]; then echo "HTTP 429 Too Many Requests" >&2; exit 1; fi\necho "result for $*"\n' "$T" "$T" > "$RD/.venv/bin/python"; chmod +x "$RD/.venv/bin/python"
r() { HOME=$H python3 -I "$W" "$@" 2>&1; }
calls() { wc -l < "$T/calls" 2>/dev/null || echo 0; }
out=$(r); rc=$?
check "1 no args: usage, exit 2" '[ $rc -eq 2 ]'
out=$(r search ClaudeAI "q one"); rc=$?
check "2 live search goes through the reader, logged LIVE" '[ $rc -eq 0 ] && [[ "$out" == *"result for"* ]] && [ "$(calls)" = 1 ] && grep -q "LIVE search" $H/.cache/reddit-reader/requests.log'
out=$(r search ClaudeAI "q one"); rc=$?
check "3 same search again: from cache, no second live call" '[ $rc -eq 0 ] && [[ "$out" == *"[cached"* ]] && [ "$(calls)" = 1 ]'
touch "$T/block"
out=$(r search ClaudeAI "q two"); rc=$?
check "4 block sign: exit 3, BLOCKED file written" '[ $rc -eq 3 ] && [ -f $H/.cache/reddit-reader/BLOCKED ] && [[ "$out" == *"STOPPED"* ]]'
rm -f "$T/block"; n=$(calls)
out=$(r search ClaudeAI "q three"); rc=$?
check "5 after a block: refuses, no request sent" '[ $rc -eq 3 ] && [ "$(calls)" = "$n" ] && [[ "$out" == *"No request sent"* ]]'
out=$(r status); rc=$?
check "6 status shows BLOCKED and the live-call count" '[ $rc -eq 0 ] && [[ "$out" == *"BLOCKED: "*"HTTP 429"* ]] && [[ "$out" == *"live calls logged: 2"* ]]'
# installer
out=$(HOME=$H sh "$D/install-research.sh" 2>&1); rc=$?
check "7 skill installed, points at this module's wrapper" '[ $rc -eq 0 ] && grep -qF "$D/reddit search" $H/.claude/skills/reddit/SKILL.md && ! grep -q "@RESEARCH_DIR@" $H/.claude/skills/reddit/SKILL.md'
check "7b skill runs as a Sonnet subagent (#116)" 'grep -qx "model: sonnet" $H/.claude/skills/reddit/SKILL.md && grep -qx "context: fork" $H/.claude/skills/reddit/SKILL.md'
HOME=$H sh "$D/install-research.sh" >/dev/null; HOME=$H sh "$D/install-research.sh" undo >/dev/null
check "8 reinstall backs up outside skills/; undo removes it" '[ ! -e $H/.claude/skills/reddit ] && ls $H/.local/state/claude-setup/backups | grep -q reddit-SKILL'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
