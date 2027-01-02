# shellcheck shell=bash
# Part 2 of test_route_cards_to_workers.sh, sourced by it (#1048): the whole file made
# the linter use 300+ MB. Same shell and variables; it sees
# each part alone, so SC2154 (unassigned variable) is off.
# shellcheck disable=SC2016,SC2034,SC2154
# SA: #250 STOP-ALL
reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/state/STOP-ALL"; r
chk "SA12 STOP-ALL: no routing, no start" '[ $RC = 0 ] && [[ $OUT == *"STOP-ALL set; not routing"* ]] && [[ $LOG != *start* ]]'
rm -f "$T/state/STOP-ALL"; reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/stop-mid"; r; rm -f "$T/stop-mid"
chk "SA18 switch set mid-run: worker not started" '[ $RC = 0 ] && [[ $OUT == *"STOP-ALL set, not starting"* ]] && [[ $LOG != *start* ]]'
r --stop-all
chk "SA13 --stop-all runs even with STOP-ALL set" '[ $RC = 0 ]'
rm -f "$T/state/STOP-ALL"
reset; cards "$(card 5 Queued 3 "$W")"
python3 -I -c 'import fcntl,sys,time
f=open(sys.argv[1],"w");fcntl.flock(f,fcntl.LOCK_EX);open(sys.argv[2],"w").close();time.sleep(4)' "$T/routes.db.lock" "$T/locked" &
HP=$!; for _ in $(seq 50); do [ -e "$T/locked" ] && break; sleep 0.1; done
ROUTE_LOCK_WAIT=10 r --stop-all
chk "SA14 --stop-all waits for a held lock, then runs" '[ $RC = 0 ] && [[ $OUT != *"another route run"* ]]'
wait $HP; rm -f "$T/locked"
python3 -I -c 'import fcntl,sys,time
f=open(sys.argv[1],"w");fcntl.flock(f,fcntl.LOCK_EX);open(sys.argv[2],"w").close();time.sleep(4)' "$T/routes.db.lock" "$T/locked" &
HP=$!; for _ in $(seq 50); do [ -e "$T/locked" ] && break; sleep 0.1; done
ROUTE_LOCK_WAIT=1 r --stop-all
chk "SA15 --stop-all lock timeout -> exit 1" '[ $RC = 1 ] && [[ $OUT == *"another route run"* ]]'
r
chk "SA16 normal run with lock held: quiet exit 0" '[ $RC = 0 ]'
wait $HP; rm -f "$T/locked"

# G: fix runs on a red or conflicting worker PR (plan step 3a)
review "ci: build"
chk "G0 setup: route in review" '[ "$(rows)" = "5:claude2:review" ]'
r
chk "G1 red PR -> fix run started with --fix URL" '[[ $LOG == *"start claude2 5 --fix u12"* ]] && [ "$(rows)" = "5:claude2:running" ]'
chk "G2 fix run: card to Now + status line" '[[ $LOG == *"act now 5 claude2"* && $LOG == *"act status 5 claude2"* ]]'
chk "G3 fix counted (n=1, head h1)" '[ "$(fx)" = "1:0:h1" ]'
ended
chk "G4 fix run ends, PR open -> back to review" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *failure* ]]'
r
chk "G5 same head < 10 min -> wait, no start" '[[ $OUT == *"same head; waiting"* ]] && [[ $LOG != *start* ]]'
sql "update fixes set last=last-700"; r
chk "G6 same head after 10 min -> fix run 2" '[[ $LOG == *"start claude2 5 --fix u12"* ]] && [ "$(fx)" = "2:0:h1" ]'
ended; pr5 OPEN h2 "ci: @bob https://evil.example/x <!-- ask: y --> www.e.example"; r
chk "G7 cap: no 3rd run, one note" '[[ $LOG != *start* && $LOG == *"act note 5 claude2"*"after 2 fix runs"* ]] && [ "$(fx)" = "2:1:h1" ]'
chk "G8 note sanitized (no @, links, markers)" '[[ $LOG != *"@"* && $LOG != *evil* && $LOG != *"www."* && $LOG != *"<!--"* ]]'
: >"$T/log"; r
chk "G9 cap note not repeated" '[[ $LOG != *note* && $LOG != *start* ]]'

review "ci: build"; r; ended; pr5 OPEN h2 "ci: build"; r
chk "G10 new head -> fix run at once (no gap)" '[[ $LOG == *"start claude2 5 --fix u12"* ]] && [ "$(fx)" = "2:0:h2" ]'

review "conflict"; r
chk "G11 conflict -> fix run" '[[ $LOG == *"--fix u12"* ]]'
review "conflict"; sql "update routes set started=1, miss=3"; r
python3 -I -c 'import sqlite3,sys,time
c=sqlite3.connect(sys.argv[1]); s,m=c.execute("select started,miss from routes").fetchone()
sys.exit(0 if s>time.time()-60 and m==0 else 1)' "$T/routes.db"
chk "G12 fix start resets started and miss" '[ $? = 0 ]'

review ""; r
chk "G13 no fix (green/pending/UNKNOWN) -> wait, no start" '[[ $LOG != *start* ]] && [ "$(rows)" = "5:claude2:review" ] && [ -z "$(fx)" ]'
review "ci: build"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "G14 limits high -> no fix run" '[[ $OUT == *"not now (limits"* && $LOG != *start* ]] && [ -z "$(fx)" ]'
review "ci: build"; : >"$T/stop-mid"; r; rm -f "$T/stop-mid" "$T/state/STOP-ALL"
chk "G15 STOP-ALL mid-run -> no fix run" '[[ $LOG != *start* ]] && [ -z "$(fx)" ]'
review "ci: build"; r --dry-run
chk "G16 dry-run -> would start, nothing done" '[[ $OUT == *"would start a fix run"* ]] && [ -z "$LOG" ] && [ -z "$(fx)" ] && [ "$(rows)" = "5:claude2:review" ]'
review "ci: build"; touch "$T/start-fails"; r; rm -f "$T/start-fails"
chk "G17 fix start fails -> row stays review, round used" '[[ $OUT == *"fix start failed"* ]] && [ "$(rows)" = "5:claude2:review" ] && [ "$(fx)" = "1:0:h1" ]'
review "ci: build"; r; pr5 CLOSED h1 ""; ended
chk "G18 fix run ends, PR closed -> free, no failure" '[[ $OUT == *"fix run ended, PR closed"* ]] && [ -z "$(rows)" ] && [[ $LOG != *failure* && $LOG != *"move 5 Queued"* ]]'
review "ci: build"; r; rm -rf "$T/proc/45"; pr5 CLOSED h1 ""
echo '{"result":"DECISION: rewrite the test?"}' >"$T/out/5.out"; : >"$T/log"; r
chk "G19 DECISION from a fix run -> flag + free" '[[ $LOG == *"act unlabel 5"* && $LOG != *"act ask"* ]] && [ -z "$(rows)" ]'

review ""; printf '[{"number":11,"state":"OPEN","url":"u11","head":"x","fix":"ci: a"},{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":""}]' >"$T/prs/5"; r
chk "G20 only the route's own PR counts" '[[ $LOG != *start* ]] && [ -z "$(fx)" ]'
# #275: a fix run waits while the worker runs another card
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 3 "$W")"
sql "update routes set state='running' where card=5"; rm -rf "$T/proc/45"
pr5 OPEN h1 ""; r; pr5 OPEN h1 "ci: build"; : >"$T/log"; r
chk "G21 worker busy -> fix waits, no 2nd process" '[[ $OUT == *"worker busy"* ]] && [[ $LOG != *"--fix"* ]] && [[ $(rows) == *"9:claude2:running"* ]]'
# the busy card ends in the same tick and a new card waits: the
# deferred fix goes first, else new cards starve it (846 skips)
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 3 "$W")" "$(card 7 Queued 3 "$W")"
printf '[{"number":19,"state":"OPEN","url":"u19","head":"g","fix":""}]' >"$T/prs/9"
rm -rf "$T/proc/49"; : >"$T/log"; r
chk "G22 worker frees in same tick -> fix before new card" '[[ $LOG == *"start claude2 5 --fix u12"* && $LOG != *"start claude2 7"* ]]'

# V: shadow auto-review of a green worker PR (plan step 3b-0)
# called only inside chk strings (eval): SC2317, SC2329 (newer shellcheck)
# shellcheck disable=SC2317,SC2329
rv() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s:%s"%r for r in c.execute("select pr,head,rc,verdict from reviews order by at")))' "$T/routes.db"; }
rvage() { sql "update reviews set at=at-3700"; }
rvnow() { sql "update reviews set at=strftime('%s','now')"; }
review ""; r
chk "V1 green PR -> one review, row kept" '[[ $LOG == "review 12"* ]] && [ "$(rv)" = "u12:h1:0:changes" ] && [ "$(rows)" = "5:claude2:review" ]'
: >"$T/log"; r
chk "V2 same head: no second review" '[[ $LOG != *review* ]]'
rvage; r
chk "V2 same head after 1 h: still none" '[[ $LOG != *review* ]]'
rvage5() { sql "update reviews set at=at-600"; }
rvnow; pr5 OPEN h2 ""; r
chk "V3 head after a changes verdict: waits 5 min" '[[ $LOG != *review* ]] && [[ $OUT == *"5 min after a fix push"* ]]'
rvage5; r
chk "V3 ... after a changes verdict, 10 min: reviewed (#506)" '[[ $LOG == *"review 12"* ]] && [[ $(rv) == *"u12:h2:0:changes"* ]]'
# a plain re-push (earlier verdict not "changes", no fix run) keeps the 1 h gap
# #4820: load gate defers a review at most ROUTE_REVIEW_MAX_DEFER s
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; rm -f "$STATE_DIR/review-deferred.json"
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","pending":false}]' >"$T/prs/5"
printf '#!/bin/sh\necho "pain $*" >>"%s/log"\n' "$T" >"$T/bin/pain"; chmod +x "$T/bin/pain"
export PAIN_CMD=$T/bin/pain ROUTE_MAX_LOAD=8
host 1000000 11; r; r
chk "V30 load 11 > 8, first deferral: no review, time kept" '[[ $LOG != *review* ]] && [ -z "$(rv)" ] && [[ $OUT == *"load high"* ]] && [ -s "$STATE_DIR/review-deferred.json" ]'
python3 -I -c 'import json,sys,time
p=sys.argv[1]; d=json.load(open(p))
json.dump({k: time.time()-2000 for k in d}, open(p,"w"))' "$STATE_DIR/review-deferred.json"
r
chk "V31 deferred past 1800 s: review runs, pain raised" '[[ $LOG == *"review 12"* ]] && [[ $LOG == *"pain --kind idle_with_work"* ]]'
rm -f "$T/proc"/*.x; host 1000000 0.5
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; printf '{}' >"$STATE_DIR/review-deferred.json"
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","pending":false}]' >"$T/prs/5"
host 20000 11; r; r
python3 -I -c 'import json,sys,time
p=sys.argv[1]; d=json.load(open(p))
json.dump({k: time.time()-2000 for k in d}, open(p,"w"))' "$STATE_DIR/review-deferred.json"
r
chk "V32 low memory is never overridden" '[[ $LOG != *review* ]] && [[ $OUT == *"low on memory"* ]]'
host 1000000 0.50; unset PAIN_CMD ROUTE_MAX_LOAD
# #798: checks pending -> held; red -> fix run, no review; green -> reviewed
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","pending":true}]' >"$T/prs/5"; r
r  # first tick adopts the PR into a review row; second tick may review
chk "V22 pending checks: no review, says so" '[[ $LOG != *review* ]] && [ -z "$(rv)" ] && [[ $OUT == *"checks pending"* ]]'
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"ci: lint","pending":false}]' >"$T/prs/5"; r
chk "V23 red checks: no review (fix run owns it)" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","pending":false}]' >"$T/prs/5"; r; r
chk "V24 green: reviewed" '[[ $LOG == *"review 12"* ]] && [ -n "$(rv)" ]'
review ""; echo no-blocking-findings >"$T/review.verdict"; r; : >"$T/log"
rvnow; pr5 OPEN h2 ""; r
chk "V3b plain re-push right after a review: waits 5 min" '[[ $LOG != *review* ]] && [[ $OUT == *"auto-review waits"* ]]'
rvage5; r
chk "V3b plain re-push after 10 min: reviewed (#1509)" '[[ $LOG == *"review 12"* ]] && [[ $(rv) == *"u12:h2:0:"* ]]'
# a fix run on the old head, then a new head: short gap, even if the verdict was not "changes"
review ""; echo no-blocking-findings >"$T/review.verdict"; r; : >"$T/log"
sql "insert into fixes(pr,card,n,noted,last,head) values('u12',5,1,0,0,'h1')"
rvnow; pr5 OPEN h2 ""; rvage5; r
chk "V3c fix run then new head, 10 min: reviewed" '[[ $LOG == *"review 12"* ]]'
review ""; echo 2 >"$T/review.rc"; r; : >"$T/log"
chk "V4 rc 2: kept as a retry" '[ "$(rv)" = "u12:h1:2:" ]'
rm -f "$T/review.rc"; rvage; r
chk "V4 rc 2 retried after 1 h" '[[ $LOG == *"review 12"* ]] && [ "$(rv)" = "u12:h1:0:changes" ]'
review ""; echo 3 >"$T/review.rc"; r; : >"$T/log"; rvage5; r
chk "V5 rc 3 (bad output): retried once after 5 min (#588)" '[[ $LOG == *"review 12"* ]] && [ "$(rv)" = "u12:h1:3:" ]'
: >"$T/log"; rvage; r
chk "V5 rc 3 twice: final, not retried, says so" '[[ $LOG != *review* ]] && [[ $OUT == *"gave up after 2 runs"* ]] && [ "$(rv)" = "u12:h1:3:" ]'
review ""; echo 3 >"$T/review.rc"; r; : >"$T/log"; r
chk "V5 rc 3 retry waits 5 min" '[[ $LOG != *review* ]]'
rm -f "$T/review.rc"; rvage5; r
chk "V5 rc 3 then ok: verdict kept (#588 PR 369 case)" '[ "$(rv)" = "u12:h1:0:changes" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; pr5 OPEN h1 ""; echo "$(date +%s),95,10" >"$T/limits.csv"; : >"$T/log"; r
chk "V6 limits high: no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
: >"$T/limits.csv"; : >"$T/state/STOP-ALL"; r; rm -f "$T/state/STOP-ALL"
chk "V7 STOP-ALL: no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
ROUTE_REVIEW=off r
chk "V8 ROUTE_REVIEW=off: no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
r --dry-run
chk "V9 dry run: would, no call" '[[ $OUT == *"would auto-review PR 12"* ]] && [[ $LOG != *review* ]] && [ -z "$(rv)" ]'
r
chk "V10 post: only the post, no other act" '[[ $LOG == "reap claude2 5 45"$'"'"'\n'"'"'"review 12"$'"'"'\n'"'"'"act reviewpost 12 $T/rev/pr-12-h1.md" ]] && [ "$(rows)" = "5:claude2:review" ]'
review ""; : >"$T/review.kill"; r; rm -f "$T/review.kill"
# #1487: the review is detached now; a killed review (137) is saved, no verdict
chk "V12 review killed mid-run: rc 137 row, no verdict" '[ "$(rv)" = "u12:h1:137:" ]'
: >"$T/log"; r
chk "V12 next tick: no new review" '[[ $LOG != *review* ]]'

# V21 (#635): same head, PR body edited -> a new review of head+body
prb() { printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","bodytag":"%s"}]' "$1" >"$T/prs/5"; }
review ""; prb aaaaaaaa; r; : >"$T/log"; rvage; r
chk "V21 same head, same body: no new review" '[[ $LOG != *review* ]] && [ "$(rv)" = "u12:h1-aaaaaaaa:0:changes" ]'
prb bbbbbbbb; rvage5; r
chk "V21 same head, body edited: new review, own row (5 min gap)" '[[ $LOG == *"review 12"* ]] && [ "$(rv)" = "u12:h1-aaaaaaaa:0:changes u12:h1-bbbbbbbb:0:changes" ]'
chk "V21 ... its post names the head+body file" '[[ $LOG == *"reviewpost 12 $T/rev/pr-12-h1-bbbbbbbb.md"* ]]'

# V13-V19 (#432, step 3b-1): "changes" is posted once per (pr, head)
pa() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s" % (r[0], "posted" if r[1] else "none") for r in c.execute("select head,posted_at from reviews order by at")))' "$T/routes.db"; }
review ""; r
chk "V13 changes -> posted, posted_at set" '[[ $LOG == *"act reviewpost 12 $T/rev/pr-12-h1.md"* ]] && [ "$(pa)" = "h1:posted" ]'
: >"$T/log"; rvage; r
chk "V14 same head again: not posted twice" '[[ $LOG != *reviewpost* && $LOG != *review* ]]'
rvnow; pr5 OPEN h2 ""; rvage; r
chk "V14 new head: its own post" '[[ $LOG == *"reviewpost 12 $T/rev/pr-12-h2.md"* ]] && [ "$(pa)" = "h1:posted h2:posted" ]'
for v in no-blocking-findings needs-main-review; do
  review ""; echo $v >"$T/review.verdict"; r
  chk "V15 $v: never posted" '[[ $LOG == "review 12" ]] && [ "$(pa)" = "h1:none" ]'
done
review ""; : >"$T/actfail-reviewpost"; r
chk "V16 post fails: not marked, review kept" '[ "$(pa)" = "h1:none" ] && [ "$(rv)" = "u12:h1:0:changes" ]'
rm -f "$T/actfail-reviewpost"; : >"$T/log"; r
chk "V16 post retried next tick, no new review" '[[ $LOG == "act reviewpost 12 "* ]] && [ "$(pa)" = "h1:posted" ]'
review ""; : >"$T/actfail-reviewpost"; r; rm -f "$T/actfail-reviewpost"; : >"$T/log"
ROUTE_REVIEW=off r
chk "V17 kill switch: failed post is not retried" '[[ $LOG != *reviewpost* ]] && [ "$(pa)" = "h1:none" ]'
review ""; echo 3 >"$T/review.rc"; r
chk "V18 refused review (rc 3): nothing posted" '[[ $LOG != *reviewpost* ]]'
review ""; echo 2 >"$T/review.rc"; r
chk "V18 retry review (rc 2): nothing posted" '[[ $LOG != *reviewpost* ]]'
review ""; r --dry-run
chk "V19 dry run: nothing posted" '[[ $LOG != *reviewpost* ]]'
# an old DB without posted_at is upgraded in place
review ""; sql "alter table reviews drop column posted_at"; r
chk "V20 old table without posted_at is upgraded" '[ "$(pa)" = "h1:none" ] || [ "$(pa)" = "h1:posted" ]'
review "ci: build"
chk "V11 red PR: fix run, no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'

# P: tools/route-prs (fake gh, fake config)
RP=${RP:-"$D/tools/route-prs"}
cat >"$T/bin/gh" <<'EOF2'
#!/bin/bash
# #1374: route-prs reads comments, reviews, commits over REST;
# served from the same view.json fixture (gh pr view shape)
if [ "$1 $2" = "api --paginate" ]; then echo "$*" >>"$RT/view-args"
  [ -e "$RT/view.json" ] || exit 1
  exec python3 -I - "$3" "$RT/view.json" <<'PY'
import json, sys
path, d = sys.argv[1], json.load(open(sys.argv[2]))
if "/commits" in path:  # #1541: pulls/N/commits, {d, m} per commit
    for c in d["commits"]:
        print(json.dumps({"d": c["committedDate"],
                          "m": len(c.get("parents") or [1]) > 1}))
    sys.exit(0)
key = "comments" if "/issues/" in path else "reviews"
for m in d.get(key) or []:
    print(json.dumps({"login": (m.get("author") or {}).get("login"),
          "body": m.get("body"),
          "at": m.get("createdAt") or m.get("submittedAt")}))
PY
fi
if [ "$1" = api ]; then echo "$*" >"$RT/api-args"; echo apiuser; exit; fi
echo "$*" >>"$RT/gh-args"; echo "${GH_CALLER:-none}" >>"$RT/gh-caller"
# #353: each line of gh-fails is one bad reply, used up in order
if [ -s "$RT/gh-fails" ]; then m=$(head -1 "$RT/gh-fails"); sed -i 1d "$RT/gh-fails"
  case $m in empty) exit 0;; cut) echo '[{"number":'; exit 0;;
  *) echo "HTTP 504: 504 Gateway Timeout" >&2; exit 1;; esac; fi
DEF='[{"number":1,"state":"OPEN","url":"u1","headRefName":"claude2/185-x"},
{"number":2,"state":"MERGED","url":"u2","headRefName":"claude2/18-y","headRefOid":"h2","mergedAt":"2026-12-14T09:00:00Z"},
{"number":3,"state":"OPEN","url":"u3","headRefName":"claude3/18-z"}]'
if [ -e "$RT/gh.json" ]; then J=$(cat "$RT/gh.json"); else J=$DEF; fi
# #1554: `pr view N` answers with the list entry of PR N
if [ "$1 $2" = "pr view" ]; then
  exec python3 -I -c 'import json,sys
print(json.dumps([x for x in json.loads(sys.argv[1]) if str(x["number"]) == sys.argv[2]][0]))' "$J" "$3"
fi
echo "$J"
EOF2
chmod +x "$T/bin/gh"; echo "PUBLIC_REPO=OWNER/PUB" >"$T/board.env"
export ROUTE_PRS_BACKOFF=0.01 ROUTE_PRS_CACHE_TTL=0 ROUTE_PRS_CACHE_DIR=$T/prs-cache
p() { rm -f "$T/gh-args"; OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" "$@" 2>&1); RC=$?; }
# #830: route-act unlabel hands the card back: manager label added
cat >"$T/bin/gh-act" <<'XEOF'
#!/usr/bin/env bash
echo "$*" >>"$T_GHACT"
XEOF
chmod +x "$T/bin/gh-act"; : >"$T/gh-act.log"
echo "REPO=OWNER/BOARD" >"$T/act.env"
OUT=$(T_GHACT=$T/gh-act.log GH=$T/bin/gh-act BOARD_CONFIG=$T/act.env tools/route-act unlabel 5 2>&1); RC=$?
chk "P0a unlabel: removes worker-ok and adds manager (#830)" '[ $RC = 0 ] && grep -q "issue edit 5 .*--remove-label worker-ok --add-label manager" "$T/gh-act.log"'
p claude2 18
chk "P1 only WORKER/CARD- branches, mergedAt passed (#331)" '[ "$OUT" = "[{\"number\": 2, \"state\": \"MERGED\", \"url\": \"u2\", \"head\": \"h2\", \"fix\": \"\", \"pending\": false, \"pending_why\": \"\", \"changes\": false, \"ask\": \"\", \"ask_at\": 0, \"sent_back\": false, \"ok_head\": false, \"merged\": \"2026-12-14T09:00:00Z\", \"title\": \"\", \"reddit\": [], \"bodytag\": \"e3b0c442\"}]" ]'
chk "P2 public repo, all states" '[[ $(cat "$T/gh-args") == *"-R OWNER/PUB --state all"* ]]'
# #353: checks of all 100 PRs in one query -> GitHub 504
chk "P2b all-PR list: no checks, no mergeable" '[[ $(head -1 "$T/gh-args") == *headRefOid*mergedAt* && $(head -1 "$T/gh-args") != *statusCheckRollup* && $(head -1 "$T/gh-args") != *mergeable* ]]'
chk "P2c no open PR of mine -> two gh calls (all + open, #1091)" '[ "$(wc -l <"$T/gh-args")" = 2 ]'
p 'a;b' 1
chk "P3 bad worker name -> exit 2" '[ $RC = 2 ]'
: >"$T/board.env"; p claude2 18
chk "P4 no PUBLIC_REPO -> exit 2" '[ $RC = 2 ] && [[ $OUT == *"no PUBLIC_REPO"* ]]'
echo "PUBLIC_REPO=OWNER/PUB" >"$T/board.env"
# #567: Reddit-query lines of the PR body -> "reddit" (worker text, as is)
printf '[{"number":4,"state":"OPEN","url":"u4","headRefName":"claude2/18-q","headRefOid":"h4","mergeable":"MERGEABLE","statusCheckRollup":[],"body":"x\\nReddit-query: a b\\n  reddit-query: r/sub: c\\nReddit-query:\\nno Reddit-query: mid"}]' >"$T/gh.json"
p claude2 18; OUT=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["reddit"])' <<<"$OUT")
chk "P9r body lines -> reddit list (own line only)" '[ "$OUT" = "['"'a b', 'r/sub: c'"']" ]'
rm -f "$T/gh.json"
gj() { # MERGEABLE ROLLUP-JSON [STATE]: one PR, print its fix
  printf '[{"number":9,"state":"%s","url":"u9","headRefName":"claude2/18-a","headRefOid":"h9","mergeable":"%s","statusCheckRollup":%s}]' \
    "${3:-OPEN}" "$1" "$2" >"$T/gh.json"
  p claude2 18; OUT=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["fix"])' <<<"$OUT"); }
CR() { printf '{"__typename":"CheckRun","name":"%s","status":"%s","conclusion":"%s"}' "$@"; }
SC() { printf '{"__typename":"StatusContext","context":"%s","state":"%s"}' "$@"; }
gj MERGEABLE "[]"
chk "P5 open PR -> last call: pr view N, mergeable, rollup (#1554)" '[ "$(wc -l <"$T/gh-args")" = 3 ] && [[ $(tail -1 "$T/gh-args") == *"pr view 9 "*mergeable,statusCheckRollup* ]]'
gj MERGEABLE "[$(CR lint COMPLETED FAILURE),$(CR test COMPLETED SUCCESS),$(CR build COMPLETED TIMED_OUT)]"
chk "P6 red CheckRuns -> ci: sorted names" '[ "$OUT" = "ci: build, lint" ]'
gj MERGEABLE "[$(SC ext ERROR)]"
chk "P7 StatusContext ERROR -> ci" '[ "$OUT" = "ci: ext" ]'
gj CONFLICTING "[$(CR lint COMPLETED FAILURE)]"
chk "P8 conflict wins over red" '[ "$OUT" = "conflict" ]'
gj MERGEABLE "[$(CR lint COMPLETED FAILURE),$(CR test IN_PROGRESS "")]"
chk "P9 red + pending CheckRun -> wait" '[ -z "$OUT" ]'
gj MERGEABLE "[$(CR lint COMPLETED FAILURE),$(SC ext PENDING)]"
chk "P10 red + pending StatusContext -> wait" '[ -z "$OUT" ]'
gj UNKNOWN "[]"
chk "P11 UNKNOWN, no checks -> no fix" '[ -z "$OUT" ]'
gj MERGEABLE "[$(CR a COMPLETED SUCCESS),$(CR b COMPLETED SKIPPED),$(CR c COMPLETED NEUTRAL)]"
chk "P12 green/skipped/neutral -> no fix" '[ -z "$OUT" ]'
gj CONFLICTING "[]" CLOSED
chk "P13 closed PR -> no fix" '[ -z "$OUT" ]'
gj MERGEABLE '[{"name":"old","status":"COMPLETED","conclusion":"FAILURE"}]'
chk "P14 CheckRun without __typename -> ci" '[ "$OUT" = "ci: old" ]'
# #312: pending = a check still runs (Stop hook counts only done PRs)
gp() { gj "$@"; OUT=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["pending"])' <<<"$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" claude2 18)"); }
gp MERGEABLE "[$(CR a COMPLETED SUCCESS),$(CR b IN_PROGRESS "")]"
chk "P16 running CheckRun -> pending" '[ "$OUT" = True ]'
gp MERGEABLE "[$(SC ext EXPECTED)]"
chk "P17 expected StatusContext -> pending" '[ "$OUT" = True ]'
gp MERGEABLE "[$(CR a COMPLETED SUCCESS),$(SC ext SUCCESS)]"
chk "P18 all done -> not pending" '[ "$OUT" = False ]'
gp MERGEABLE "[$(CR b IN_PROGRESS "")]" CLOSED
chk "P19 closed PR -> not pending" '[ "$OUT" = False ]'
# >128 KiB of gh output (one argv string max, man 2 execve)
python3 -I -c '
import json
c = [{"__typename": "CheckRun", "name": "n" * 60,
      "status": "COMPLETED", "conclusion": "SUCCESS"}] * 40
x = [{"number": i, "state": "MERGED", "url": "u", "mergeable":
      "UNKNOWN", "headRefName": "claude2/%d-x" % i,
      "headRefOid": "h", "statusCheckRollup": c}
     for i in range(100)]
print(json.dumps(x))' >"$T/gh.json"
p claude2 18
chk "P15 gh output >128 KiB -> still parsed" \
  '[ $RC = 0 ] && [ $(wc -c <"$T/gh.json") -gt 131072 ] && [[ $OUT == "[{\"number\": 18,"* ]]'
# #340/#344 changes: an owner comment or review newer than the head
# commit with the marker line or a fallback prefix; never "Fixed".
# Fake PR JSON both ways.
gv() { # COMMIT-DATE [STATE] [FIELD]: one PR + view.json, print FIELD
  printf '[{"number":9,"state":"%s","url":"u9","headRefName":"claude2/18-a","headRefOid":"h9"}]' "${2:-OPEN}" >"$T/gh.json"
  python3 -I -c 'import json,sys; print(json.dumps({"commits": [{"committedDate": "2026-01-01T00:00:00Z"}, {"committedDate": sys.argv[1]}], "comments": json.loads(sys.argv[2]), "reviews": json.loads(sys.argv[3])}))' "$1" "${CM:-[]}" "${RV:-[]}" >"$T/view.json"
  rm -f "$T/view-args" "$T/api-args"
  OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env ROUTE_OWNER=${OWN-me} "$RP" claude2 18 | python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0][sys.argv[1]])' "${3:-changes}"); }
cm() { # DATE BODY [AUTHOR]
  python3 -I -c 'import json,sys; print(json.dumps({"createdAt": sys.argv[1], "body": sys.argv[2], "author": {"login": sys.argv[3]}}))' "$1" "$2" "${3:-me}"; }
MK='<!-- manager: changes -->'
CM="[$(cm 2026-12-14T05:33:24Z "$MK
Rename X to Y.")]" gv 2026-12-14T05:32:19Z
chk "P20 marker line, newer than head -> changes" '[ "$OUT" = True ]'
# #547: ask_at = epoch of that review (the router compares it to the last fix run)
CM="[$(cm 2026-12-14T05:33:24Z "$MK
Rename X to Y.")]" gv 2026-12-14T05:32:19Z OPEN ask_at
chk "P20b ask_at is the review time as epoch (#547)" '[ "$OUT" = 1797226404 ]'
chk "P21 REST reads of PR 9 on the public repo, no pr view (#1374)" '[ "$(cut -d" " -f1-3 "$T/view-args" | tr "\n" " ")" = "api --paginate repos/OWNER/PUB/issues/9/comments?per_page=100 api --paginate repos/OWNER/PUB/pulls/9/reviews?per_page=100 api --paginate repos/OWNER/PUB/pulls/9/commits?per_page=100 " ]'
CM="[$(cm 2026-12-14T05:33:24Z "$MK
Rename X to Y.")]" gv 2026-12-14T05:40:00Z
chk "P22 worker pushed after it -> no changes" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Fixed: changed X")]" gv 2026-12-14T05:40:00Z
chk "P23 worker reply 'Fixed: changed X' -> no changes (#344 bug)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Fixed: quoted the request:
$MK")]" gv 2026-12-14T05:40:00Z
chk "P23b body starting Fixed never counts, even with marker" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "One CHANGE needed")]" gv 2026-12-14T05:40:00Z
chk "P23c plain 'change' word -> no changes" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Reviewed by the manager: approved")]" gv 2026-12-14T05:40:00Z
chk "P24 newer approval comment -> no changes" '[ "$OUT" = False ]'
RV='[{"submittedAt":"2026-12-14T06:00:00Z","body":"Manager review: rename it","author":{"login":"me"}}]' gv 2026-12-14T05:40:00Z
chk "P25 bare 'Manager review' (review) -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Manager review: good, merge it")]" gv 2026-12-14T05:40:00Z
chk "P25j approval 'Manager review: good' -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "[claude] Review: changes - add a test")]" gv 2026-12-14T05:40:00Z
chk "P25b fallback '[claude] Review: changes' -> changes" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] Review: changes - add X")]" gv 2026-12-14T05:40:00Z
chk "P25k '[L4 claude] Review: changes' -> changes (#566)" '[ "$OUT" = True ]'
# #348: my comments get a "[claude] " prefix; #566: the bare
# "Manager review" prefix no longer counts with or without it
CM="[$(cm 2026-12-14T06:00:00Z "[claude] Manager review: good")]" gv 2026-12-14T05:40:00Z
chk "P25h '[claude] Manager review' -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] Manager review: good")]" gv 2026-12-14T05:40:00Z
chk "P25i '[L4 claude] Manager review' -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "[claude] Manager review (auto)
$MK

[auto-review] changes (PR 9, head h9)")]" gv 2026-12-14T05:40:00Z
chk "P25l route-act auto review (marker line) -> changes (#566)" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] $MK
Rename X.")]" gv 2026-12-14T05:40:00Z
chk "P25m speaker tag before marker line -> changes (#746)" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] $MK
Rename X.")]" gv 2026-12-14T05:40:00Z OPEN ask_at
chk "P25n speaker tag before marker line -> ask_at set (#746)" '[ "$OUT" != 0 ]'
# #1340: a send-back stands until a new commit; plain comments never cancel it
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] $MK
Rename X."),$(cm 2026-12-14T06:10:00Z "noted; review when CI green")]" gv 2026-12-14T05:40:00Z
chk "P26 marker then plain manager comment, same head -> changes (#1340)" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK
Rename X."),$(cm 2026-12-14T06:10:00Z "noted; review when CI green")]" gv 2026-12-14T06:20:00Z
chk "P26b new head commit after the marker -> no changes (#1340)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "see [a] [b] $MK")]" gv 2026-12-14T05:40:00Z
chk "P25o two tags or text before marker -> no changes (#746)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK" stranger)]" gv 2026-12-14T05:40:00Z
chk "P25c marker from another login -> no changes" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK
old ask"),$(cm 2026-12-14T06:30:00Z "Fixed: done"),$(cm 2026-12-14T07:00:00Z "[claude] Review: changes - new ask")]" gv 2026-12-14T05:40:00Z OPEN ask
chk "P25d ask = newest request, a Fixed before it answers only the old one (#4754)" '[ "$OUT" = "[claude] Review: changes - new ask" ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK")]" gv 2026-12-14T05:40:00Z OPEN ask
chk "P25e marker-only request -> ask is the body" '[ "$OUT" = "$MK" ]'
CM="[$(cm 2026-12-14T06:00:00Z "Fixed: x")]" gv 2026-12-14T05:40:00Z OPEN ask
chk "P25f no request -> ask empty" '[ -z "$OUT" ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK" apiuser)]" OWN="" gv 2026-12-14T05:40:00Z
chk "P25g no ROUTE_OWNER -> owner from gh api user" '[ "$OUT" = True ] && [ -e "$T/api-args" ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK")]" gv 2026-12-14T05:40:00Z CLOSED
chk "P26 closed PR -> no changes, no view call" '[ "$OUT" = False ] && [ ! -e "$T/view-args" ]'
# #879: the approve-pr file pr-N-HEAD12.ok for the head clears the ask; a comment never does
gh9() { printf '[{"number":9,"state":"OPEN","url":"u9","headRefName":"claude2/18-a","headRefOid":"abcdef1234567890"}]' >"$T/gh.json"; python3 -I -c 'import json,sys; print(json.dumps({"commits": [{"committedDate": sys.argv[1]}], "comments": json.loads(sys.argv[2]), "reviews": []}))' 2026-12-14T05:40:00Z "$CM" >"$T/view.json"
  OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env ROUTE_OWNER=me REVIEW_DIR=$T/rev "$RP" claude2 18 | python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["changes"])'); }
ASK=$(cm 2026-12-14T06:00:00Z "$MK
fix")
rm -rf "${T:?}/rev"; mkdir -p "$T/rev"; : >"$T/rev/pr-9-abcdef123456.ok"
CM="[$ASK]" gh9
chk "P28 .ok for the head -> no changes (#879)" '[ "$OUT" = False ]'
rm -f "$T/rev/"*; : >"$T/rev/pr-9-1234567890ab.ok"
CM="[$ASK]" gh9
chk "P29 .ok for an older head -> still changes (#879)" '[ "$OUT" = True ]'
rm -f "$T/rev/"*
CM="[$ASK,$(cm 2026-12-14T06:10:00Z "Manager: OK on abcdef1"),$(cm 2026-12-14T06:11:00Z "[L4 claude] Manager: OK (head abcdef1)")]" gh9
chk "P29b OK comments but no .ok -> still changes (#879)" '[ "$OUT" = True ]'
# #2583: the .ok clears the send-back only when written after it (ask at 06:00Z)
: >"$T/rev/pr-9-abcdef123456.ok"; touch -d 2026-12-14T05:59:58Z "$T/rev/pr-9-abcdef123456.ok"
CM="[$ASK]" gh9
chk "P29c .ok older than the send-back -> still changes (#2583)" '[ "$OUT" = True ]'
touch -d 2026-12-14T06:00:05Z "$T/rev/pr-9-abcdef123456.ok"
CM="[$ASK]" gh9
chk "P29d .ok newer than the send-back -> no changes (#2583)" '[ "$OUT" = False ]'
rm -f "$T/rev/"*
gv 2026-12-14T05:40:00Z; echo "not json" >"$T/view.json"; GH=$T/bin/gh BOARD_CONFIG=$T/board.env ROUTE_OWNER=me "$RP" claude2 18 >"$T/o" 2>&1; rc=$?
chk "P27 bad view output -> changes false, still exit 0" '[ $rc = 0 ] && [ -e "$T/view-args" ] && grep -q "changes.: false" "$T/o"'
rm -f "$T/view.json"
# #353: retry with backoff when gh gives a bad reply
gf() { printf '%s\n' "$@" >"$T/gh-fails"; }
gj MERGEABLE "[$(CR lint COMPLETED FAILURE)]"; gf empty; p claude2 18
chk "R1 empty reply once -> retried, right result" '[ $RC = 0 ] && [[ $OUT == *"try 1/3: bad JSON"* && $OUT == *\"fix\":\ \"ci:\ lint\"* ]] && [ "$(wc -l <"$T/gh-args")" = 4 ]'
gf cut; p claude2 18
chk "R2 cut-off JSON once -> retried, exit 0, says why" '[ $RC = 0 ] && [[ $OUT == *"try 1/3: bad JSON"* ]] && [[ $OUT == *\"fix\"* ]]'
gf 504 504 504; p claude2 18
chk "R3 3 bad replies -> exit 1, 3 tries, no JSON" '[ $RC = 1 ] && [[ $OUT == *"try 3/3: HTTP 504"* ]] && [ "$(wc -l <"$T/gh-args")" = 3 ] && [[ $OUT != *\"fix\"* ]]'
printf '%s\n' x 504 >"$T/gh-fails"; sed -i 1d "$T/gh-fails"; p claude2 18
chk "R4 pr view retried too" '[ $RC = 0 ] && [ "$(wc -l <"$T/gh-args")" = 4 ] && [[ $(tail -1 "$T/gh-args") == *"pr view"* ]]'
gf 504 504; s=$(date +%s%N); ROUTE_PRS_BACKOFF=0.5 p claude2 18; s=$(( ($(date +%s%N)-s)/1000000 ))
chk "R5 backoff grows: 0.5s + 1s waits" '[ $RC = 0 ] && [ "$s" -ge 1500 ]'
rm -f "$T/gh.json" "$T/gh-fails"
# #836: GH_CALLER names the tool; pr list replies are cached
rm -f "$T/gh-caller"; p claude2 18
chk "T1 gh runs with GH_CALLER=route-prs" '[ "$(sort -u "$T/gh-caller")" = route-prs ]'
export ROUTE_PRS_CACHE_TTL=60
rm -rf "$T/prs-cache"; p claude3 18; c=$(wc -l <"$T/gh-args")
rm -f "$T/gh-args"; p claude2 18; p claude3 18; p claude2 18
chk "T2 warm cache: 3 more lookups -> no gh call" '[ "$c" = 3 ] && [ ! -e "$T/gh-args" ]'
chk "T2b every worker still gets its own PRs" 'p claude2 18; [[ $OUT == *u2* && $OUT != *u3* ]] && p claude3 18 && [[ $OUT == *u3* && $OUT != *u2* ]]'
touch -d "2 minutes ago" "$T"/prs-cache/*.json; p claude2 18
chk "T3 older than the TTL -> asked again" '[ "$(wc -l <"$T/gh-args")" = 2 ]'
rm -rf "$T/prs-cache"; gf 504 504 504; p claude2 18; rm -f "$T/gh-fails"; p claude2 18
chk "T4 a failed lookup is not cached" '[ $RC = 0 ] && [ "$(wc -l <"$T/gh-args")" = 2 ]'
cf=("$T"/prs-cache/*.json); printf 'junk' >"${cf[0]}"; p claude2 18
chk "T5 a damaged cache file -> asked again" '[ $RC = 0 ] && [ "$(wc -l <"$T/gh-args")" = 1 ]'
export ROUTE_PRS_CACHE_TTL=0
rm -f "$T/gh.json" "$T/gh-fails"

