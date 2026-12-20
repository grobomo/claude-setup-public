#!/usr/bin/env bash
# Tests #1335: run-live-desk phase 3: per-card Claude session
# (start, resume, lock batching, card switch, daily cap, failure).
# Stub claude, stub gh, stub watching, stub secretary, fake clock.
# Usage: bash tests/test_run_live_desk_session.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH=$T/gh WATCHING_CMD=$T/watching STATE_DIR=$T/sd REPO=O/R
export CLAUDE_CMD=$T/claude SECRETARY_CMD=$T/sec DESK_NOW=1000000
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
D=$(dirname "$0")
case "$*" in
  *issues/*/comments*) cat "$D/comments.json" ;;
  *) echo '{"title":"Card title","body":"Card body"}' ;;
esac
STUB
cat > "$T/watching" <<'STUB'
#!/usr/bin/env bash
cat "$(dirname "$0")/watched"
STUB
cat > "$T/claude" <<'STUB'
#!/usr/bin/env bash
D=$(dirname "$0")
echo "$*" | tr "\n" " " >> "$D/claude.log"; echo >> "$D/claude.log"
[ -e "$D/fail" ] && exit 3
echo '{"session_id":"SID-'"$(wc -l < "$D/claude.log")"'"}'
STUB
cat > "$T/sec" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$(dirname "$0")/sec.log"
STUB
chmod +x "$T"/gh "$T"/watching "$T"/claude "$T"/sec
run() { out=$("$ROOT/tools/run-live-desk" --once 2>&1); }
calls() { [ -e "$T/claude.log" ] && wc -l < "$T/claude.log" || echo 0; }
c() { printf '{"id":%s,"author_association":"OWNER","user":{"type":"User"},"body":"%s"}' "$@"; }
sess() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1])).get(sys.argv[2],{}).get("sid",""))' "$T/sd/live-desk-sessions.json" "$1"; }

echo "#7" > "$T/watched"
echo "[$(c 1 old)]" > "$T/comments.json"
run
echo "[$(c 1 old),$(c 2 first)]" > "$T/comments.json"
run
check "first comment starts a session" '[ "$(calls)" = 1 ] && ! grep -q -- --resume "$T/claude.log" && grep -q "sonnet" "$T/claude.log" && grep -q "max-turns 10" "$T/claude.log" && grep -q "Card title" "$T/claude.log"'
check "session id stored" '[ "$(sess 7)" = SID-1 ]'
echo "[$(c 1 old),$(c 2 first),$(c 3 second)]" > "$T/comments.json"
run
check "second comment resumes same id" '[ "$(calls)" = 2 ] && tail -1 "$T/claude.log" | grep -q -- "--resume SID-1"'

# busy lock: two comments wait, then go in one turn
echo "[$(c 1 old),$(c 2 first),$(c 3 second),$(c 4 a),$(c 5 b)]" > "$T/comments.json"
exec 9> "$T/sd/live-desk-7.lock"; flock -n 9
run
check "busy lock: no claude call" '[ "$(calls)" = 2 ]'
exec 9>&-
run
check "after lock: one turn with both comments" '[ "$(calls)" = 3 ] && tail -1 "$T/claude.log" | grep -q "comment on #7: a" && tail -1 "$T/claude.log" | grep -q "comment on #7: b"'

# failure: not marked seen, retried
echo "[$(c 1 old),$(c 2 first),$(c 3 second),$(c 4 a),$(c 5 b),$(c 6 c)]" > "$T/comments.json"
touch "$T/fail"
run
check "claude fails: rc 1" '[ "$(calls)" = 4 ]'
rm "$T/fail"
run
check "failed comment retried, not lost" '[ "$(calls)" = 5 ] && tail -1 "$T/claude.log" | grep -q "comment on #7: c"'
run
check "then marked seen" '[ "$(calls)" = 5 ]'

# switch: card 8 starts at once; card 7 id gone after 2 min
echo "#8" > "$T/watched"
echo "[$(c 10 old)]" > "$T/comments.json"
run
echo "[$(c 10 old),$(c 11 hi)]" > "$T/comments.json"
run
check "new card starts its own session at once" '[ "$(calls)" = 6 ] && ! tail -1 "$T/claude.log" | grep -q -- --resume && [ -n "$(sess 8)" ]'
check "old id kept right after switch" '[ -n "$(sess 7)" ]'
export DESK_NOW=1000130
run
check "old id dropped after 2 min" '[ -z "$(sess 7)" ] && [ -n "$(sess 8)" ]'

# cap
export DESK_NOW=2000000 DESK_DAILY_TURNS=1
echo "[$(c 10 old),$(c 11 hi),$(c 12 x)]" > "$T/comments.json"
run
echo "[$(c 10 old),$(c 11 hi),$(c 12 x),$(c 13 y)]" > "$T/comments.json"
run
# shellcheck disable=SC2034
n=$(calls)
echo "[$(c 10 old),$(c 11 hi),$(c 12 x),$(c 13 y),$(c 14 z)]" > "$T/comments.json"
run
check "cap: one cap reply, no more claude calls" '[ "$(calls)" = "$n" ] && [ "$(wc -l < "$T/sec.log")" = 1 ] && grep -q "desk is off for today, queued normally" "$T/sec.log"'
echo "== $pass passed, $fail failed"
[ "$fail" = 0 ]
