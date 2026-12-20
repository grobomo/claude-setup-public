#!/bin/bash
# Offline tests for watch-ci-failures.py (#983). A fake GH replays files from
# a temp dir. S=path overrides the script (mutation checks).
D=$(cd "$(dirname "$0")/../../../.." && pwd)
S=${S:-"$D/modules/claude/role-agents/watch-ci-failures.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

export STATE_DIR=$T/state CI_REPO=o/r FAKE=$T/fake GH=$T/gh
mkdir -p "$FAKE"
cat >"$GH" <<'FAKEGH'
#!/bin/bash
echo "$*" >>"$FAKE/calls"
[ -e "$FAKE/fail" ] && { echo "boom" >&2; exit 1; }
case "$1" in
  api) case "$*" in
         */runs\ *) cat "$FAKE/runs.json" ;;
         */jobs) cat "$FAKE/jobs.json" ;;
       esac ;;
  run) cat "$FAKE/log.txt" ;;
esac
FAKEGH
chmod +x "$GH"
# RC is read inside the quoted chk expressions (eval), which shellcheck cannot see
# shellcheck disable=SC2034
run() { OUT=$(python3 -I "$S" 2>&1); RC=$?; }
INBOX=$STATE_DIR/roles/ci/inbox.jsonl; SEEN=$STATE_DIR/roles/ci/seen.json
runs() { # ids...
  python3 -c '
import json,sys
print(json.dumps({"workflow_runs":[{"id":int(i),"name":"ci","head_branch":"main",
 "head_sha":"abc"+i,"event":"push","created_at":"2026-12-17T10:%02d:00Z"%(int(i)%60),
 "html_url":"u/"+i} for i in sys.argv[1:]]}))' "$@" >"$FAKE/runs.json"; }
echo '{"jobs":[{"name":"unit","conclusion":"failure"},{"name":"lint","conclusion":"success"}]}' >"$FAKE/jobs.json"
printf 'line1\nline2\n' >"$FAKE/log.txt"
n() { [ -f "$INBOX" ] && wc -l <"$INBOX" || echo 0; }

runs 1 2; run
chk "first run: exit 0" '[ $RC = 0 ]'
chk "first run: no inbox" '[ ! -s "$INBOX" ]'
chk "first run: both ids seen" '[ "$(python3 -c "import json;print(sorted(json.load(open(\"$SEEN\"))))")" = "[1, 2]" ]'
chk "first run: one api call, no job fetch" '[ "$(wc -l <"$FAKE/calls")" = 1 ] && grep -q "status=failure" "$FAKE/calls" && grep -q "per_page=50" "$FAKE/calls"'

runs 1 2 3; run
chk "new run appended once" '[ "$(n)" = 1 ]'
chk "entry fields" 'python3 -c "
import json;e=json.loads(open(\"$INBOX\").readline())
assert e[\"run_id\"]==3 and e[\"workflow\"]==\"ci\" and e[\"branch\"]==\"main\"
assert e[\"sha\"]==\"abc3\" and e[\"event\"]==\"push\" and e[\"url\"]==\"u/3\"
assert e[\"failed_jobs\"]==[\"unit\"] and e[\"log_tail\"]==\"line1\nline2\" and e[\"triaged\"] is False
assert e[\"created_at\"]"'
run
chk "second call appends nothing" '[ "$(n)" = 1 ]'

cp "$SEEN" "$T/seen.before"; wc -c <"$INBOX" >"$T/inbox.size"
runs 1 2 3 4; touch "$FAKE/fail"; run
chk "api error: exit 0, one log line" '[ $RC = 0 ] && [ "$(wc -l <<<"$OUT")" = 1 ] && grep -q "state unchanged" <<<"$OUT"'
chk "api error: state unchanged" 'cmp -s "$SEEN" "$T/seen.before" && [ "$(wc -c <"$INBOX")" = "$(cat "$T/inbox.size")" ]'
rm "$FAKE/fail"

# error on the very first run must not create seen.json (else the next run would seed, losing nothing but also hiding)
rm -rf "$STATE_DIR"; touch "$FAKE/fail"; run
chk "first-run api error: no state written" '[ $RC = 0 ] && [ ! -e "$SEEN" ]'
rm "$FAKE/fail"

# log tail capped: 400 lines of 100 bytes -> at most 150 lines and 20 KB
python3 -c '
for i in range(400): print("L%03d "%i + "x"*94)' >"$FAKE/log.txt"
runs 1; run; runs 1 5; run
chk "log tail capped" 'python3 -c "
import json;e=json.loads(open(\"$INBOX\").readline())
t=e[\"log_tail\"];assert len(t.splitlines())<=150 and len(t.encode())<=20480
assert t.splitlines()[-1].startswith(\"L399\")"'

# FAIL line 500 lines before the end survives; cap holds
python3 -c '
for i in range(600): print("unit\tTest\t"+("FAIL: test_serve_comms_app.sh case 7" if i==100 else "L%03d "%i+"x"*94))' >"$FAKE/log.txt"
runs 1 5 6; run
chk "early FAIL line kept, cap holds" 'python3 -c "
import json;e=json.loads(open(\"$INBOX\").read().splitlines()[-1])
t=e[\"log_tail\"];assert \"FAIL: test_serve_comms_app\" in t and len(t.encode())<=20480
assert \"L599\" in t.splitlines()[-1]"'

# seen cap 2000, oldest dropped
python3 -c 'import json;json.dump(list(range(10,2010)),open("'"$SEEN"'","w"))'
runs 5000 ; run
chk "seen capped at 2000, oldest dropped" 'python3 -c "
import json;s=json.load(open(\"$SEEN\"));assert len(s)==2000 and s[-1]==5000 and 10 not in s and 11 in s"'

# STOP-ALL: nothing happens
rm -rf "$STATE_DIR"; mkdir -p "$STATE_DIR"; touch "$STATE_DIR/STOP-ALL"; : >"$FAKE/calls"; run
chk "STOP-ALL: no gh call, no state" '[ $RC = 0 ] && [ ! -s "$FAKE/calls" ] && [ ! -e "$SEEN" ]'

# #1625: conditional request. The fake answers like gh -i: headers + ETag, and
# 304 (gh exits 1, "HTTP 304") when If-None-Match matches.
cat >"$GH" <<'FAKEGH'
#!/bin/bash
echo "$*" >>"$FAKE/calls"
case "$1" in
  api) case "$*" in
         */runs\ *) if [[ "$*" == *"If-None-Match: \"e1\""* ]]; then echo "gh: HTTP 304" >&2; exit 1; fi
                 printf 'HTTP/2.0 200 OK\r\nEtag: "e1"\r\n\r\n'; cat "$FAKE/runs.json" ;;
         */jobs) cat "$FAKE/jobs.json" ;;
       esac ;;
  run) cat "$FAKE/log.txt" ;;
esac
FAKEGH
rm -rf "$STATE_DIR"; printf 'line1\n' >"$FAKE/log.txt"; : >"$FAKE/calls"
runs 1; run; rm -f "$STATE_DIR/roles/ci/etag.txt"; runs 1 2; run
chk "etag: first run stores it" '[ "$(cat "$STATE_DIR/roles/ci/etag.txt")" = "\"e1\"" ]'
: >"$FAKE/calls"; wc -c <"$INBOX" >"$T/inbox.size"; run
chk "etag: second call sends If-None-Match" 'grep -q "If-None-Match: \"e1\"" "$FAKE/calls"'
chk "etag: 304 -> exit 0, one call, nothing new, says unchanged" '[ $RC = 0 ] && [ "$(wc -l <"$FAKE/calls")" = 1 ] && grep -q "unchanged (304)" <<<"$OUT" && [ "$(wc -c <"$INBOX" 2>/dev/null || echo 0)" = "$(cat "$T/inbox.size" 2>/dev/null || echo 0)" ]'
rm -f "$STATE_DIR/roles/ci/etag.txt"; : >"$FAKE/calls"; run
chk "etag: no stored etag -> full read, no If-None-Match" '! grep -q "If-None-Match" "$FAKE/calls" && [ -s "$STATE_DIR/roles/ci/etag.txt" ]'

# #1520: no CI_REPO. gh fails -> 75 + error text; gh prints nothing -> 2 + hint.
G2=$T/gh2; printf '#!/bin/bash\necho "HTTP 502 blip" >&2; exit 1\n' >"$G2"; chmod +x "$G2"
# shellcheck disable=SC2034
OUT=$(env -u CI_REPO GH="$G2" python3 -I "$S" 2>&1); RC=$?
chk "gh repo view fails: exit 75, error text, no CI_REPO hint" '[ $RC = 75 ] && grep -q "gh repo view failed: HTTP 502 blip; retry next run" <<<"$OUT" && ! grep -q "CI_REPO" <<<"$OUT"'
printf '#!/bin/bash\nexit 0\n' >"$G2"
# shellcheck disable=SC2034
OUT=$(env -u CI_REPO GH="$G2" python3 -I "$S" 2>&1); RC=$?
chk "gh prints no repo: exit 2 + CI_REPO hint" '[ $RC = 2 ] && grep -q "set CI_REPO" <<<"$OUT"'
chk "unit: SuccessExitStatus=75" 'grep -q "^SuccessExitStatus=75" "$(dirname "$S")/watch-ci-failures.service"'

echo "$P passed, $F failed"; [ "$F" = 0 ]
