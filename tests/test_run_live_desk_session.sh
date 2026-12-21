#!/usr/bin/env bash
# Tests #1335: run-live-desk --once hands new user comments to a per-card
# claude session: first starts, later resumes, busy lock batches, switch
# drops the old id after 2 min, daily cap replies once, failure is retried.
# Stub claude, gh, watching, secretary. Usage: bash tests/test_run_live_desk_session.sh
# shellcheck disable=SC2034  # id7, before are read inside eval strings of check()
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=${KEEPT:-$(mktemp -d)}
[ -n "${KEEPT:-}" ] || trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_CMD=$T/claude GH=$T/gh WATCHING_CMD=$T/watching SECRETARY=$T/sec STATE_DIR=$T/sd REPO=O/R DESK_NOW=1000000
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
D=$(dirname "$0")
case "$*" in
  *comments*) cat "$D/comments.json" ;;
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
printf '%s\n' "$*" | tr '\n' ' ' | sed 's/$/\n/' >> "$D/claude.log"
[ -e "$D/fail" ] && exit 1
echo "{\"session_id\":\"sess-$(wc -l < "$D/claude.log")\",\"result\":\"ok\"}"
STUB
cat > "$T/sec" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$(dirname "$0")/sec.log"
STUB
chmod +x "$T"/gh "$T"/watching "$T"/claude "$T"/sec
run() { out=$("$ROOT/tools/run-live-desk" --once 2>&1); [ -n "${DBG:-}" ] && echo "$out" >&2; }
calls() { [ -e "$T/claude.log" ] && wc -l < "$T/claude.log" || echo 0; }
c() { printf '{"id":%s,"author_association":"OWNER","user":{"type":"User"},"body":"%s"}' "$@"; }
sess() { python3 -I -c 'import json,sys; print((json.load(open(sys.argv[1])).get(sys.argv[2]) or {}).get("id",""))' "$T/sd/live-desk-sessions.json" "$1"; }

echo "#7" > "$T/watched"
echo "[$(c 1 old)]" > "$T/comments.json"; run   # first sight
echo "[$(c 1 old),$(c 2 first)]" > "$T/comments.json"; run
check "first comment starts a session (no --resume, card text, model, turns)" \
  '[ "$(calls)" = 1 ] && ! grep -q -- --resume "$T/claude.log" && grep -q "Card title" "$T/claude.log" && grep -q -- "--model sonnet" "$T/claude.log" && grep -q -- "--max-turns 10" "$T/claude.log" && grep -q "comment 2: first" "$T/claude.log"'
check "session id stored" '[ "$(sess 7)" = sess-1 ]'

echo "[$(c 1 old),$(c 2 first),$(c 3 second)]" > "$T/comments.json"; run
check "second comment resumes the same id" '[ "$(calls)" = 2 ] && tail -1 "$T/claude.log" | grep -q -- "--resume sess-1" && ! tail -1 "$T/claude.log" | grep -q "Card title"'
run
check "seen after rc 0: no third call" '[ "$(calls)" = 2 ]'

# busy lock: hold it, two comments arrive, nothing runs; later one turn has both
echo "[$(c 1 old),$(c 4 aaa),$(c 5 bbb)]" > "$T/comments.json"
( flock -n 9 && sleep 3 ) 9>"$T/sd/live-desk-7.lock" &
sleep 0.5
run
check "busy lock: no claude call" '[ "$(calls)" = 2 ]'
wait
run
check "later: one resumed turn holds both comments" '[ "$(calls)" = 3 ] && tail -1 "$T/claude.log" | grep -q "comment 4: aaa" && tail -1 "$T/claude.log" | grep -q "comment 5: bbb" && tail -1 "$T/claude.log" | grep -q -- "--resume"'

# failure: not marked seen, retried
touch "$T/fail"
echo "[$(c 1 old),$(c 6 retry)]" > "$T/comments.json"; run
check "claude fails: no id marked seen" '[ "$(calls)" = 4 ] && python3 -I -c "import json,sys; sys.exit(json.load(open(sys.argv[1]))[\"7\"]>=6)" "$T/sd/live-desk-seen.json"'
check "failed resume drops the stale id" '[ -z "$(sess 7)" ]'
rm "$T/fail"; run
check "retry sends the comment again, fresh session" '[ "$(calls)" = 5 ] && tail -1 "$T/claude.log" | grep -q "comment 6: retry" && ! tail -1 "$T/claude.log" | grep -q -- --resume && [ -n "$(sess 7)" ]'

# switch: card 8 starts at once; card 7 id kept 2 min then gone
id7=$(sess 7)
echo "#8" > "$T/watched"
echo "[$(c 20 old)]" > "$T/comments.json"; run
echo "[$(c 20 old),$(c 21 hello)]" > "$T/comments.json"; run
check "new card starts its own session at once" '[ "$(calls)" = 6 ] && [ -n "$(sess 8)" ] && [ "$(sess 8)" != "$id7" ] && ! tail -1 "$T/claude.log" | grep -q -- --resume'
check "old id still kept right after the switch" '[ "$(sess 7)" = "$id7" ]'
export DESK_NOW=$((1000000+119)); run
check "old id kept at 119 s" '[ "$(sess 7)" = "$id7" ]'
export DESK_NOW=$((1000000+121)); run
check "old id gone after 2 min" '[ -z "$(sess 7)" ] && [ -n "$(sess 8)" ]'

# cap
export DESK_NOW=2000000 DESK_DAILY_TURNS=2
echo "[$(c 20 old),$(c 21 hello),$(c 22 one)]" > "$T/comments.json"; run   # turn 1 today
echo "[$(c 20 old),$(c 21 hello),$(c 22 one),$(c 23 two)]" > "$T/comments.json"; run   # turn 2
before=$(calls)
echo "[$(c 20 old),$(c 21 hello),$(c 22 one),$(c 23 two),$(c 24 three)]" > "$T/comments.json"; run
echo "[$(c 20 old),$(c 21 hello),$(c 22 one),$(c 23 two),$(c 24 three),$(c 25 four)]" > "$T/comments.json"; run
check "cap reached: no claude call" '[ "$(calls)" = "$before" ]'
check "cap reply sent once" '[ "$(grep -c "desk is off for today, queued normally" "$T/sec.log")" = 1 ] && grep -q "^say O/R#8 " "$T/sec.log"'
export DESK_NOW=$((2000000+86400))
echo "[$(c 20 old),$(c 21 hello),$(c 22 one),$(c 23 two),$(c 24 three),$(c 25 four),$(c 26 five)]" > "$T/comments.json"; run
check "next day: turns run again" '[ "$(calls)" = $((before+1)) ]'
echo "== $pass passed, $fail failed"
[ "$fail" = 0 ]
