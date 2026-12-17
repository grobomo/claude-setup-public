#!/bin/bash
# Tests the swipe review of gsu steps (#563): gsu_review.py rules and
# the /api/gsu-* endpoints of serve-comms-app.py (fake gh, board and
# claude; no network). The gestures run in the browser test.
# shellcheck disable=SC2016  # check() gets single-quoted code on purpose
D=$(cd "$(dirname "$0")" && pwd); S=$D/../serve-comms-app.py
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# --- unit tests of the data module
out=$(python3 -I - "$D/.." <<'PY' 2>&1
import os, sys, tempfile
sys.path.insert(0, sys.argv[1])
import gsu_review as g
q = tempfile.mkdtemp()
import atexit, shutil
atexit.register(shutil.rmtree, q, True)  # #1097: no leak
open(q + "/7.steps", "w").write("# Fix thing\n# comment\n/usr/bin/a one\n\n/usr/bin/b two\n")
open(q + "/3.steps", "w").write("/usr/bin/c\n")
open(q + "/9.steps", "w").write("caf\xe9\n") if False else None
st = g.read_steps(q, [7, 3, 8])  # 8 has no file
assert [s["n"] for s in st] == [3, 7, 7] and [s["k"] for s in st] == [1, 1, 2], st
assert st[1]["title"] == "Fix thing" and st[0]["title"] == "(no title)"
assert all(g.ID.fullmatch(s["id"]) for s in st)
d = {"steps": {}, "plan": None}
# the final card approves only when no step is denied or open
try: g.approve_plan(d, st); raise SystemExit("approved with no answers")
except ValueError: pass
for s in st[:2]: g.decide(d, st, s["id"], "approve")
g.decide(d, st, st[2]["id"], "deny")
assert g.blockers(d, st) == [st[2]["id"]]
try: g.approve_plan(d, st); raise SystemExit("approved with a denial")
except ValueError: pass
g.decide(d, st, st[2]["id"], "question")
assert g.blockers(d, st) == [st[2]["id"]]  # a question is not an approval
# back keeps earlier answers: answers are by step id, not by position
g.decide(d, st, st[2]["id"], "approve")
assert g.approve_plan(d, st)["hash"] == g.plan_hash(st)
# any new answer drops the plan approval
g.decide(d, st, st[0]["id"], "deny"); assert d["plan"] is None
# an edited step is a new step: its old answer is gone
open(q + "/3.steps", "w").write("/usr/bin/c changed\n")
st2 = g.read_steps(q, [7, 3])
assert st2[0]["id"] != st[0]["id"] and st[0]["id"] not in g.answers(d, st2)
for bad in (("nope", "approve"), (st[0]["id"], "maybe")):
    try: g.decide(d, st, *bad); raise SystemExit("accepted " + str(bad))
    except ValueError: pass
assert g.approve_plan({"steps": {}, "plan": None}, []) if False else True
try: g.approve_plan({"steps": {}, "plan": None}, []); raise SystemExit("empty plan")
except ValueError: pass
print("ok")
PY
)
check "GS1 data rules: ids, blockers, back keeps answers, edited step resets, empty plan refused" '[ "$out" = ok ]'

# --- server
mkdir -p "$T/q" "$T/st" "$T/rec" "$T/wiki"
printf '# Fix thing\n/usr/bin/a one\n/usr/bin/b two\n' > "$T/q/7.steps"
printf '/usr/bin/c\n' > "$T/q/3.steps"
cp "$D/fake-gh.py" "$T/gh"; chmod +x "$T/gh"
printf '#!/bin/sh\necho "#3 [Pending approval] x"\necho "#7 [Pending approval] y"\necho "#8 [Pending approval] no steps file"\n' > "$T/board"; chmod +x "$T/board"
cat > "$T/claude" <<'C'
#!/usr/bin/env python3
import json, os, sys
open(os.environ["CL_ARGS"], "w").write(json.dumps(sys.argv[1:]))
open(os.environ["CL_RUNS"], "a").write("x\n")
print(json.dumps({"result": 'ok {"line": "Installs a script ✓"}', "session_id": "11111111-2222-3333-4444-555555555555", "usage": {}}))
C
chmod +x "$T/claude"
# shellcheck source=/dev/null
. "$D/lib/free_port.sh"; TP=${TEST_PORT:-$(free_port)}
U=http://127.0.0.1:$TP
export GH=$T/gh BOARD=$T/board GSU_QUEUE_DIR=$T/q STATE_DIR=$T/st COMMS_REPO=o/r BIND=127.0.0.1 PORT=$TP POSTED=$T/posted \
  COMMS_PEOPLE='127.0.0.1=user1' WG_PEOPLE_FILE=$T/none CLAUDE_BIN=$T/claude SCOPE_CMD='' RECEPTION_DIR=$T/rec \
  CL_ARGS=$T/cl_args CL_RUNS=$T/runs FEED_SUMMARY_BUDGET=3 COMMS_LIVE_DIR=$T/live APPROVE_REPOS='' WIKI_MD=$T/wiki STEP_CHAT_WAIT=0.2 STEP_CHAT_TRIES=3
python3 -I "$S" >"$T/log" 2>&1 & PID=$!
for _ in $(seq 50); do curl -s "$U/" >/dev/null && break; sleep .2; done
TOK=$(curl -s "$U/" | sed -n 's/.*data-token="\([^"]*\)".*/\1/p')
post() { curl -s -o "$T/body" -w '%{http_code}' -H 'Content-Type: application/json' -d "$2" "$U/api/$1"; }
plan() { curl -s "$U/api/gsu-plan"; }
jq_() { python3 -I -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
out=$(plan)
check "GS2 plan lists the steps of Pending approval cards that have a steps file, in order" '[ "$(echo "$out" | jq_ "[(s[\"n\"],s[\"k\"]) for s in d[\"steps\"]]")" = "[(3, 1), (7, 1), (7, 2)]" ]'
S1=$(echo "$out" | jq_ 'd["steps"][0]["id"]'); S2=$(echo "$out" | jq_ 'd["steps"][1]["id"]'); S3=$(echo "$out" | jq_ 'd["steps"][2]["id"]')
c1=$(post gsu-decide "{\"id\":\"$S1\",\"d\":\"approve\"}")
out=$c1; check "GS3 a POST needs the page token (403 without)" '[ "$c1" = 403 ]'
c=$(post gsu-sum "{\"token\":\"$TOK\",\"id\":\"$S1\"}"); out=$(cat "$T/body")
check "GS4 Haiku summary: no tools, ASCII, cached (1 run for 2 asks)" 'post gsu-sum "{\"token\":\"$TOK\",\"id\":\"$S1\"}" >/dev/null; [ "$c" = 200 ] && [ "$(wc -l < $T/runs)" = 1 ] && [[ "$out" == *"Installs a script"* ]] && [[ "$out" != *"\\u2713"* ]] && python3 -I -c "import json,sys; a=json.load(open(sys.argv[1])); assert a[a.index(\"--model\")+1]==\"haiku\" and a[a.index(\"--tools\")+1]==\"\"" $T/cl_args'
c=$(post gsu-sum "{\"token\":\"$TOK\",\"id\":\"99:1:deadbeef\"}"); out=$c
check "GS5 summary of an unknown step is 404; a malformed id is 400" '[ "$c" = 404 ] && [ "$(post gsu-sum "{\"token\":\"$TOK\",\"id\":\"x; rm\"}")" = 400 ]'
c=$(post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S1\",\"d\":\"approve\"}"); out=$c
check "GS6 approve saves, posts no comment" '[ "$c" = 200 ] && [ ! -s "$T/posted" ]'
c=$(post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S2\",\"d\":\"deny\",\"text\":\"\"}"); out=$c
check "GS7 deny or question without text is 400 and saves nothing" '[ "$c" = 400 ] && [ "$(plan | jq_ "list(d[\"answers\"]) == [\"$S1\"]")" = True ]'
c=$(post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S2\",\"d\":\"deny\",\"text\":\"too broad\"}"); out=$(cat "$T/posted")
check "GS8 deny posts the reason on the right card, with the exact step" '[ "$c" = 200 ] && [[ "$out" == *"repos/o/r/issues/7/comments"* && "$out" == *"denied: too broad"* && "$out" == *"/usr/bin/a one"* ]]'
c=$(post gsu-plan-ok "{\"token\":\"$TOK\"}"); out=$(cat "$T/body")
check "GS9 plan approval refused (409, names the blockers) while a step is denied or open" '[ "$c" = 409 ] && [[ "$out" == *"$S2"* && "$out" == *"$S3"* ]]'
: > "$T/posted"
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S2\",\"d\":\"question\",\"text\":\"why\"}" >/dev/null
check "GS10 question posts on the card and still blocks the plan" 'grep -q "question on: why" $T/posted && [ "$(post gsu-plan-ok "{\"token\":\"$TOK\"}")" = 409 ]'
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S2\",\"d\":\"approve\"}" >/dev/null
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S3\",\"d\":\"approve\"}" >/dev/null; : > "$T/posted"
c=$(post gsu-plan-ok "{\"token\":\"$TOK\"}"); out=$(cat "$T/posted")
check "GS11 all approved: plan ok, one comment per card saying gsu and a typed yes are still needed" '[ "$c" = 200 ] && [ "$(grep -c "issues/.*/comments" $T/posted)" = 2 ] && [[ "$out" == *"typed yes"* ]] && [ "$(plan | jq_ "d[\"plan\"] is not None")" = True ]'
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S1\",\"d\":\"deny\",\"text\":\"changed my mind\"}" >/dev/null
check "GS12 a later answer drops the plan approval" '[ "$(plan | jq_ "d[\"plan\"] is None")" = True ]'
check "GS13 state file mode 600; deck.js served; page loads it before app.js" '[ "$(stat -c %a $T/st/gsu-review.json)" = 600 ] && [ "$(curl -s -o /dev/null -w %{http_code} $U/deck.js)" = 200 ] && curl -s $U/ | grep -q "deck.js\"></script><script src=\"app.js\""'
check "GS14 gesture map is in deck.js: up approve, down back, left deny, right question; plain text only" 'J=$(curl -s $U/deck.js); [[ "$J" == *"if(d==\"up\")act(\"approve\");else if(d==\"down\")go(i-1);else act(d==\"left\"?\"deny\":\"question\")"* ]] && ! grep -q "innerHTML" "$D/../deck.js"'
# --- #794: a step question also goes to the receptionist chat
unr() { curl -s "$U/api/chat-unread"; }
SID=11111111-2222-3333-4444-555555555555
: > "$T/runs"; : > "$T/posted"; rm -f "$T/st/chat-threads.json"
check "GS15 nothing unread before any question" '[ "$(unr | jq_ "d[\"n\"]")" = 0 ]'
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S2\",\"d\":\"question\",\"text\":\"why this one\"}" >/dev/null
for _ in $(seq 40); do [ "$(unr | jq_ "d[\"n\"]")" = 1 ] && break; sleep .25; done; out=$(unr)
check "GS16 question: card comment kept, chat turn named card and step, unread badge count 1" 'grep -q "question on: why this one" $T/posted && [ "$(echo "$out" | jq_ "d[\"sid\"]")" = $SID ] && python3 -I -c "import json,sys; a=json.load(open(sys.argv[1])); p=a[a.index(\"-p\")+1]; assert \"#7\" in p and \"step 1\" in p and \"/usr/bin/a one\" in p and \"why this one\" in p" $T/cl_args'
check "GS17 chat thread state file mode 600" '[ "$(stat -c %a $T/st/chat-threads.json)" = 600 ]'
c=$(post chat-seen "{\"token\":\"$TOK\",\"sid\":\"$SID\"}")
check "GS18 chat-seen clears the badge; a second call is harmless" '[ "$c" = 200 ] && [ "$(unr | jq_ "d[\"n\"]")" = 0 ] && [ "$(post chat-seen "{\"token\":\"$TOK\",\"sid\":\"$SID\"}")" = 200 ]'
out=$(post chat-seen "{\"token\":\"$TOK\",\"sid\":\"../x\"}")
check "GS19 chat-seen refuses a bad session id (400) and a missing token (403)" '[ "$out" = 400 ] && [ "$(post chat-seen "{\"sid\":\"$SID\"}")" = 403 ]'
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S3\",\"d\":\"deny\",\"text\":\"no\"}" >/dev/null; sleep 1
check "GS20 deny and approve never open a chat turn" '[ "$(unr | jq_ "d[\"n\"]")" = 0 ] && [ "$(wc -l < $T/runs)" = 1 ]'
post gsu-decide "{\"token\":\"$TOK\",\"id\":\"$S2\",\"d\":\"question\",\"text\":\"and this\"}" >/dev/null
for _ in $(seq 40); do [ "$(unr | jq_ "d[\"n\"]")" = 1 ] && break; sleep .25; done
check "GS21 a second question on the same card continues its session (--resume), unread again" '[ "$(unr | jq_ "d[\"n\"]")" = 1 ] && python3 -I -c "import json,sys; a=json.load(open(sys.argv[1])); assert a[a.index(\"--resume\")+1]==sys.argv[2]" $T/cl_args $SID'
check "GS22 page: unread poll, badge, ?sid= handoff and chat-seen call are in the served JS" 'curl -s $U/help.js | grep -q "api/chat-unread" && curl -s $U/chat.js | grep -q "api/chat-seen" && curl -s $U/chat.js | grep -q "window.history.replaceState"'
# --- #563 (c): step-level filter; the plan approval stays all-or-nothing
out=$(python3 -I - "$D/.." <<'PY' 2>&1
import sys
sys.path.insert(0, sys.argv[1])
import gsu_review as g
st = g.parse_steps(5, "# Three\n/usr/bin/a 1\n/usr/bin/b 2\n/usr/bin/c 3\n")
d = {"steps": {}, "plan": None}
for s in st: g.decide(d, st, s["id"], "approve")
g.decide(d, st, st[1]["id"], "deny")
r = g.runnable(d, st)
assert [s["k"] for s in r] == [1, 3], r
try: g.approve_plan(d, st); raise SystemExit("approve all with a denial")
except ValueError: pass
g.decide(d, st, st[1]["id"], "question")
assert [s["k"] for s in g.runnable(d, st)] == [1, 3]
d["steps"]["5:2:00000000"] = {"d": "deny"}  # an edited step: other id
g.decide(d, st, st[1]["id"], "approve")
assert len(g.runnable(d, st)) == 3
assert all(s["id"] == g.step_id(5, s["k"], s["cmd"]) for s in st)
print("ok")
PY
)
check "GS23 1 denied of 3 steps leaves 2 runnable; questioned too; approve all still refused" '[ "$out" = ok ]'
[ -n "$DEBUG_LOG" ] && cat "$T/log"
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
