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
sh "$S" claude1 >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "USER claude1 -> 2" || no "claude1 ($rc)"
sh "$S" claude3 x >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "extra arg -> 2" || no "extra arg ($rc)"
# Default runner: as-worker with a fake sudo that records the user
# and runs the command with the fake worker HOME (#262).
cat > "$T/sudo" <<'X'
#!/bin/sh
echo "$3" >> "$FAKE_LOG"; shift 4; HOME=$FAKE_HOME exec "$@"
X
chmod +x "$T/sudo"
out=$(env -u WORKER_RUN AS_WORKER_SUDO="$T/sudo" \
  AS_WORKER_LOG="$T/as.log" FAKE_LOG="$T/users" FAKE_HOME="$T/w" \
  sh "$S" --fix claude3); rc=$?
[ $rc = 0 ] && [ "$(sort -u "$T/users")" = claude3 ] \
  && ok "USER claude3 via as-worker" || no "claude3 ($rc: $out)"
grep -q rules-sync "$T/as.log" && ok "step logged" || no "no log"
exit $fail
