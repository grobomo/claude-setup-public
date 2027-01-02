#!/bin/bash
# take-screenshots.sh OUT_DIR
# Start comms-app on 127.0.0.1 with fake data (fake-gh.py) and save
# phone-size screenshots to OUT_DIR (take-screenshots.py, Playwright).
# Runs in CI (needs Chrome + playwright). Plan:
# wiki/plans/visual-qa-screenshots.md
set -u
OUT=${1:?usage: $0 OUT_DIR}
H=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$H/lib/free_port.sh"
TP=${TEST_PORT:-$(free_port)}  # #271
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
cp "$H/fake-gh.py" "$T/gh"; chmod +x "$T/gh"; mkdir -p "$T/st" "$OUT"
printf '#1 [Next] old next\n#2 [Waiting on user] needs you\n#4 [Now] P0 next\n' > "$T/st/board-snapshot.txt"
printf "%s,31.0,41.0,0\n" "$(date +%s)" > "$T/st/usage-limits.csv"  # #114
# #255: one Claude with a long step (cut with ...) and a short task
# #463: that Claude is the manager ("claude", as the checks below
# assume), not the login name (e.g. "runner" on CI): a worker whose
# card (#255) is not an open issue now shows as idle.
export CLAUDE_STATUS_NAME=claude
mkdir -p "$T/st/status"
printf '{"name":"claude","time":%s,"text":"Running the full test suite for the comms app, then the browser screenshots, then shipping the change to the server"}' "$(date +%s)" > "$T/st/status/claude.json"
printf '{"time":%s,"task":"#255 static"}' "$(date +%s)" > "$T/st/status/claude.task"
# #234: 120 old recents (named in chat) so the scroll reaches the 100 cap
python3 -c 'import json,sys; json.dump([{"n": n, "kind": "discussed", "at": 1, "title": "old %d" % n} for n in range(200, 320)], open(sys.argv[1], "w"))' "$T/st/recent-issues.json"
# #283: 130 old activity lines (issues 1000..1129) so the log pages
python3 -c 'import json,sys,time; t=int(time.time())-5000; print("".join(json.dumps({"t": t+i, "who": "user1", "ip": "127.0.0.1", "action": "comment", "n": 1000+i})+"\n" for i in range(130)), end="")' > "$T/st/app-audit.jsonl"
chmod 600 "$T/st/app-audit.jsonl"
# #233: sent replies for the Updates feed: #2 and #6 ask (needs
# you), #8 two replies (ready to test), #1 shipped, #5 fyi, #7 an
# approval ask (#582: the only item the bell counts).
python3 - "$T/st" <<'PY'
import json, sqlite3, sys
d = sys.argv[1]
c = sqlite3.connect(d + "/secretary.db")
c.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, kind, repo, issue,"
          " created, body, status, note, title, given_at, closed_at)")
c.execute("CREATE TABLE outbox (id INTEGER PRIMARY KEY, issue, body,"
          " sent_at, repo)")
for n, b in ((1, "Shipped in abc123."), (5, "Noted, no action."),
             (8, "Built the first part."), (8, "Please try it: tap X."),
             (2, "Which one? <!-- ask: a|b -->"),
             (6, "Pick one <!-- ask: yes|no -->"),
             (7, "Run it? <!-- ask-kind: approval --> <!-- ask: run|later -->")):
    c.execute("INSERT INTO outbox (issue, body, sent_at, repo) VALUES"
              " (?, ?, '2026-12-12T20:00:00Z', 'o/r')", (n, b))
c.commit()
json.dump({"base": 0, "read": {}}, open(d + "/updates-read.json", "w"))
PY
# #250: fake tools/stop-all-claude (flips the switch, no systemd)
cat > "$T/stopall" <<'X'
#!/bin/sh
case "$1" in --resume) rm -f "$STATE_DIR/STOP-ALL"; s=resumed ;;
  *) : > "$STATE_DIR/STOP-ALL"; s=stopped ;; esac
printf '{"state":"%s","detail":"x"}' "$s" > "$STATE_DIR/stop-all.status"
X
chmod +x "$T/stopall"; export STOP_ALL_CMD=$T/stopall
# #1508: fake gh toggles issues on and off; incremental reads never drop them, so read in full each time
printf '{"scores":{"safety":{"status":"ok","values":{"a_very_long_key_name_without_any_break_points_at_all":"value_value_value_value_value_value_value"}},"flow":{"status":"stale"}}}' > "$T/report.json"  # #3239
export PAIN_REPORT_JSON=$T/report.json OPEN_FULL_S=0 GH_MANY=$T/many GH_NEW=$T/new GH=$T/gh STATE_DIR=$T/st COMMS_REPO=o/r APPROVE_REPOS=o/d POSTED=$T/posted SKETCH_REPO=p/q ALERTS_ISSUES=o/alerts#1,o/alerts#2
# #1037: fake-gh.py serves the o/alerts comments; unset = a false BROKEN.
# #513: fixed schedule (no live systemd) around Mon 12 Jan 2026
# 14:00 UTC (take-screenshots.py SCHED_FROM): a 1 min heartbeat
# (repeats strip), a failed 15 min job, 4 hourly jobs at :00-:03
# (fills a row: "+N more"), a 6-hourly, a daily, a failed weekly and a one-shot job.
cat > "$T/sched.py" <<'X'
import json
F = 1768226400
def j(n, s, nx, failed=False):
    return dict(job=n, scope="user", period="sample", secs=s, last=0,
                next=nx * 10**6, failed=failed, module="",
                result="exit-code" if failed else "success")
print(json.dumps({"missing": [], "jobs": [
    j("heartbeat", 60, F), j("digest", 900, F + 180, True),
    *[j("job%d" % k, 3600, F + 60 * k) for k in range(4)],
    j("weekly", 604800, F + 2 * 86400, True),  # #518: a failed cell
    j("sync", 21600, F + 1800), j("backup", 86400, F + 13 * 3600),
    j("report", None, F + 30 * 3600)]}))
X
export SCHED_CMD=$T/sched.py
# #936: fake cards and router history for the Flow panel on /stats
D1=$(date -u -d '-1 day' +%Y-%m-%dT%H:%M:%SZ)
D2=$(date -u -d '-23 hours' +%Y-%m-%dT%H:%M:%SZ)
D3=$(date -u -d '-22 hours' +%Y-%m-%dT%H:%M:%SZ)
cat > "$T/flow-cards.json" <<J
[{"number":1,"title":"w","created":"$D1","closed":null,
 "labels":["worker-ok"],"moves":[["$D2","Queued","Now"],["$D3","Now","Verify"]]}]
J
printf '{"time":%s,"workers":{"a":{"state":"busy"}}}\n' "$(date +%s)" > "$T/st/router-history.jsonl"
export FLOW_CARDS_FILE=$T/flow-cards.json
# #187 login view: a live frame and a fake input-browser.py that
# saves the request (take-screenshots.py checks it)
mkdir -p "$T/live"; export COMMS_LIVE_DIR=$T/live INPUT_REQ=$T/input.req
printf '#!/bin/sh\ncat > "%s"\n' "$INPUT_REQ" > "$T/fake-input"
chmod +x "$T/fake-input"; export COMMS_INPUT_CMD=$T/fake-input
# #220: fake quarantined summarizer (prints its output format)
printf '%s\n' '#!/bin/sh' "echo 'raw screen: clean'" \
  "echo '<untrusted-data source=\"u\" id=\"k\" screen=\"clean\">'" \
  'echo a; echo b; echo c' "echo '- line one'" \
  "echo '</untrusted-data id=\"k\">'" > "$T/lookup"
chmod +x "$T/lookup"; export LOOKUP_BIN=$T/lookup
# #867: no systemd-run wrapper: the app's default SCOPE_CMD is
# `systemd-run --user --scope`, which the browser image (and any
# box without a user systemd) lacks: the summary got a 502 and the
# light and dark runs timed out on "line one" after 10 s.
export SCOPE_CMD=
# #238: names fail closed; the browser is a named device
export COMMS_PEOPLE=127.0.0.1=user1 WG_PEOPLE_FILE=$T/no-wg
# #384: P0 uses the REAL tools/secretary on a throwaway queue (not
# the app's feed DB above), with an older item already waiting.
cat > "$T/p0-sec" <<X
#!/bin/sh
SECRETARY_DB=$T/queue.db REPO=o/r BOARD_CMD=/bin/true GH=/bin/false exec "$H/../../../tools/secretary" "\$@"
X
chmod +x "$T/p0-sec"; export P0_SEC=$T/p0-sec
"$P0_SEC" add-local chat "older chat" "queued before the tap" >/dev/null
export BIND=127.0.0.1 PORT=$TP CLAUDE_BIN=/bin/false SECRETARY=$P0_SEC
python3 -I "$H/../serve-comms-app.py" > "$T/log" 2>&1 & PID=$!
for _ in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$TP/" && break; sleep 0.3; done
# SHOTS_CMD (#549): another shot command, e.g. the CDP one
# of the app-pages check inside the #187 browser image.
# shellcheck disable=SC2086  # a command line on purpose
${SHOTS_CMD:-python3 -I "$H/take-screenshots.py"} "http://127.0.0.1:$TP" "$OUT"; rc=$?
[ $rc = 0 ] || { echo "server log:"; cat "$T/log"; }
# SHOTS_ONLY (#1044, check-comms-app-browser --run): only the script
[ -n "${SHOTS_ONLY:-}" ] && exit $rc
# #647: the live-app UX checks: unit tests (need a browser), then one
# informational run of the tool on this fake-data app (no cards, no PNG kept)
python3 -I "$H/test_snap_live_app.py" || rc=1
# #3415: chat jump button (browser part needs the fake-data app)
python3 -I "$H/test_chat_jump_button.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_details_scroll_pinned.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_details_text_room.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_now_manager_band.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_chat_scroll_pinned.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_overlay_locks_page.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_request_ids_update.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #3728: chat Stop x (starts its own app with a fake claude that sleeps)
python3 -I "$H/test_chat_stop_button.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #4906: chat request notes, 390x844 tap, modal, closed dropdown
python3 -I "$H/../../../tests/test_comms_app_request_notes.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #4341: Assign pick flow, P0/Assign exclusive, two bars shot
python3 -I "$H/test_assign_pick_flow.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #3568: case Summarize button and Chat about this
python3 -I "$H/test_case_summarize.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #3843: Summarize stays in view under a 5 line title (phone)
python3 -I "$H/test_case_summarize_phone.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #3528: Enter adds a line, Send sends, message ids
python3 -I "$H/test_chat_enter_newline.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #3796: chat box clear x (hidden while empty, one tap clears)
python3 -I "$H/test_chat_clear_button.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #4502: iOS home-screen app: Open in Safari + Copy link
python3 -I "$H/test_approval_safari_link.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_chat_search.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
python3 -I "$H/test_chat_case_updates_toggle.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #4811: wiki header refresh, +, chat and status row in a browser
python3 -I "$H/test_wiki_header_behavior.py" "http://127.0.0.1:$TP" "$OUT" || rc=1
# #3431: browser-level mutants of the jump button; each must make
# the jump test fail (inner runs set SHOTS_ONLY, so no recursion)
R=$(cd "$H/../../.." && pwd)   # repo root, not the cwd (#3438); the TEST_CMD runs in the mutated copy, so its paths stay relative
(cd "$R" && SHOTS_ONLY=1 SHOTS_CMD="python3 -I modules/comms-app/tests/test_chat_jump_button.py" \
  "$R/tools/run-mutation" --file "$H/jump-button-mutants.tsv" \
  -- bash modules/comms-app/tests/take-screenshots.sh "$T/mut") || rc=1
# #1044: UX walker page facts on a static fixture (needs a browser)
python3 -I "$H/../../claude/role-agents/ux-walker/tests/test_facts.py" || rc=1
STATE_DIR="$T/snaps" python3 -I "$H/../../../tools/snap-live-app" --url "http://127.0.0.1:$TP/" --no-cards || echo "snap-live-app: informational, not a CI failure"
exit $rc
