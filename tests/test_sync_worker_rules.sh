#!/bin/sh
# Tests for tools/sync-worker-rules (#107). A fake worker is a temp
# HOME; WORKER_RUN runs commands with that HOME. No sudo.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$D/tools/sync-worker-rules}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/w"; echo "rule one" > "$T/mine.md"
export RULES=$T/mine.md WORKER_RUN="env HOME=$T/w"
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
out=$(sh "$S"); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q missing && ok "missing -> 1" || no "missing ($rc: $out)"
out=$(sh "$S" --fix); rc=$?
[ $rc = 0 ] && cmp -s "$T/mine.md" "$T/w/.claude/CLAUDE.md" && ok "--fix copies -> 0" || no "--fix ($rc: $out)"
out=$(sh "$S"); rc=$?
[ $rc = 0 ] && ok "same -> 0" || no "same ($rc)"
echo "rule two" >> "$T/w/.claude/CLAUDE.md"
out=$(sh "$S"); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q -- --fix && ok "drift -> 1" || no "drift ($rc: $out)"
[ ! -e "$T/w/.claude/CLAUDE.md.new" ] && ok "no temp file left" || no "temp left"
sh "$S" --bogus >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad arg -> 2" || no "bad arg ($rc)"
RULES=$T/none sh "$S" >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "no rules file -> 2" || no "no rules ($rc)"
exit $fail
