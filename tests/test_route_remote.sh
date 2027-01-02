#!/bin/bash
# Offline tests for the remote-worker part of tools/route-cards-to-workers
# (#356, plan wiki/plans/vps2-workers.md). ssh is a fake worker-ctl: a
# python script with its state in a json file. S=path overrides the
# router (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $2"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1" "$OUT"; fi; }

mkdir -p "$T/bin" "$T/proc" "$T/out" "$T/state" "$T/prs"
printf '#!/bin/bash\necho "nothing due"\n' >"$T/bin/nofile"; chmod +x "$T/bin/nofile"
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile  # #1272: never the real filer
cat >"$T/bin/cards" <<'EOF'
#!/bin/bash
cat "$RT/cards.json"
EOF
cat >"$T/bin/prs" <<'EOF'
#!/bin/bash
cat "$RT/prs/$2" 2>/dev/null || echo '[]'
EOF
# the local start: with ROUTE_PROMPT_ONLY=1 it prints a prompt, else a pid
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $* only=$ROUTE_PROMPT_ONLY" >>"$RT/log"
[ -e "$RT/refuse-$2" ] && exit 2
[ "$ROUTE_PROMPT_ONLY" = 1 ] && { echo "PROMPT for $1 card $2"; exit 0; }
mkdir -p "$RT/proc/4$2"
printf '4%s (a) b) S 1 4%s 4%s 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n' "$2" "$2" "$2" >"$RT/proc/4$2/stat"
echo "4$2 777"
EOF
cat >"$T/bin/stop" <<'EOF'
#!/bin/bash
echo "stop $*" >>"$RT/log"
EOF
cat >"$T/bin/act" <<'EOF'
#!/bin/bash
echo "act $*" >>"$RT/log"
EOF
cat >"$T/bin/fakessh" <<'EOF'
#!/usr/bin/python3 -I
import json, os, sys, time
rt = os.environ["RT"]
host, cmd = sys.argv[-2], sys.argv[-1]
t0 = cmd.split()[0]
open(rt + "/ssh.log", "a").write(f"{host} {cmd}\n")
if os.path.exists(rt + "/ssh-hang"):
    time.sleep(30)
if t0 == "stop" and os.path.exists(rt + "/ssh-stop-down"):
    sys.exit(255)  # the host drops between status and stop
if t0 == "start" and os.path.exists(rt + "/ssh-start-hang"):
    time.sleep(30)  # the answer never comes and nothing started
if os.path.exists(rt + "/ssh-down"):
    print("ssh: connect: no route to host", file=sys.stderr); sys.exit(255)
p = rt + "/remote.json"
st = json.load(open(p)) if os.path.exists(p) else {}
t = cmd.split()
users = ["claude5", "claude6"]
def save(): json.dump(st, open(p, "w"))
if t[0] == "start":
    if os.path.exists(rt + "/ssh-lost-answer"):  # started, but the answer never arrives
        st.setdefault(t[1], {})[t[2]] = {"pid": 5000 + int(t[2]), "start": 111, "state": "running", "rc": None}
        save(); time.sleep(30)
    if any(r["state"] == "running" for r in st.get(t[1], {}).values()):
        print("busy", file=sys.stderr); sys.exit(3)
    prompt = sys.stdin.read()
    open(rt + "/prompt-" + t[2], "w").write(prompt)
    st.setdefault(t[1], {})[t[2]] = {"pid": 5000 + int(t[2]), "start": 111, "state": "running", "rc": None}
    save(); print(5000 + int(t[2]), 111)
elif t[0] == "status":
    for u in users:
        sj = rt + "/ssh-status-" + u
        hj = rt + "/ssh-host-" + u  # #827
        print(json.dumps({"user": u, "status": open(sj).read() if os.path.exists(sj) else None, "routes": [
            dict(card=int(c), **{k: v for k, v in r.items() if k != "out"}) for c, r in st.get(u, {}).items()],
            **({"host": json.load(open(hj))} if os.path.exists(hj) else {})}))
elif t[0] == "result":
    r = st.get(t[1], {}).get(t[2], {})
    print(json.dumps({"card": int(t[2]), "state": r.get("state", "none"), "rc": r.get("rc"),
                      "out": r.get("out", ""), "out_truncated": False, "err_tail": ""}))
elif t[0] == "stop":
    for c, r in st.get(t[1], {}).items():
        if r["state"] == "running" and (len(t) < 3 or c == t[2]):
            r["state"] = "killed"
    save(); print(t[2], "stopped")
elif t[0] in ("notice", "notice-clear"):  # #1227
    if os.path.exists(rt + "/ssh-notice-fail"):
        print("failed", file=sys.stderr); sys.exit(1)
    print("ok")
elif t[0] == "save":  # #630
    if os.path.exists(rt + "/ssh-save-down"):
        sys.exit(255)
    if os.path.exists(rt + "/ssh-save-old"):  # worker-ctl not updated yet
        print("worker-ctl: bad command", file=sys.stderr); sys.exit(2)
    if os.path.exists(rt + "/ssh-save-fail"):
        print("failed: push"); sys.exit(1)
    print("saved: committed, pushed 1 commit(s) to claude5/5-x")
elif t[0] == "caps":  # #4036
    print("start USER CARD\nstart USER CARD [EFFORT]")
elif t[0] == "sweep":
    if os.path.exists(rt + "/sweep.txt"):
        sys.stdout.write(open(rt + "/sweep.txt").read())
EOF
# #554: a fake as-worker that only logs (a remote worker must get no notice)
printf '#!/bin/bash\necho "aw $*" >>"$RT/aw.log"\n' >"$T/bin/as-worker"
chmod +x "$T"/bin/*
export AS_WORKER=$T/bin/as-worker
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_ACT_CMD=$T/bin/act ROUTE_LIMITS=$T/limits.csv ROUTE_REVIEW=off
export ROUTE_WORKERS=claude2 ROUTE_OUT=$T/out STATE_DIR=$T/state
export ROUTE_FLAGS=$T/state/flags.jsonl ROUTE_SSH=$T/bin/fakessh
export ROUTE_HEARTBEAT=$T/hb.json ROUTE_ROSTER=$T/roster ROUTE_REMOTE=1
export ROUTE_SSH_TIMEOUT=2 ROUTE_CTL_USER=ctl
# #4036: a bad command answer files a card; never the real board
printf '#!/bin/bash\necho "$*" >>"$RT/board.log"\n' >"$T/bin/board"; chmod +x "$T/bin/board"
export ROUTE_BOARD_CMD=$T/bin/board
# #779: fake secretary, one line per item; sec-fail makes it fail
printf '#!/bin/bash\n[ -e "$RT/sec-fail" ] && exit 3\necho "$*" >>"$RT/sec.log"\n' >"$T/bin/sec"
chmod +x "$T/bin/sec"; export ROUTE_SECRETARY_CMD=$T/bin/sec
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
# #433 hermetic: nothing may read the account running the test.
# Home and XDG dirs point into $T; the exam, hint and host-load
# lookups are fakes (claude5, claude6 have an exam pass, no hints).
export HOME=$T/home XDG_STATE_HOME=$T/home/state XDG_DATA_HOME=$T/home/data XDG_CONFIG_HOME=$T/home/config
mkdir -p "$HOME"
export ROUTE_EXAM_AUTO=off  # #756: these tests do not sit exams
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude5 claude6; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
printf '#!/bin/bash\nexit 0\n' >"$T/bin/hint"; chmod +x "$T/bin/hint"
export ROUTE_HINT_CMD="$T/bin/hint --hint"
# #993 fake: card N needs the browser check if $RT/browser-N exists
# ("fail" in it: the lookup fails); each call logged in browser.log
printf '#!/bin/bash\necho "$2" >>"$RT/browser.log"\n[ "$(cat "$RT/browser-$2" 2>/dev/null)" = fail ] && exit 1\n[ -e "$RT/browser-$2" ] && echo browser\nexit 0\n' >"$T/bin/browser"
chmod +x "$T/bin/browser"; export ROUTE_BROWSER_CMD="$T/bin/browser --browser"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1500000 kB\n' >"$T/meminfo"; echo "0.1 0.1 0.1 1/100 1" >"$T/loadavg"

reset() { rm -rf "$T/routes.db" "$T/log" "$T/ssh.log" "$T/remote.json" "$T"/ssh-* "$T"/refuse-* \
  "$T"/prompt-* "$T/proc"/* "$T/prs"/* "$T/out"/* "$T/state/flags.jsonl" \
  "$T/sec-fail" "$T/state/not-saved-seen.json"; : >"$T/log"; : >"$T/ssh.log"; : >"$T/sec.log"
  : >"$T/limits.csv"; printf 'vps2 claude5 1\n' >"$T/roster"; }
card() { printf '{"number":%s,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}' "$1" "$2"; }
cards() { local IFS=,; echo "[$*]" >"$T/cards.json"; }
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log"); SSH=$(cat "$T/ssh.log"); }
rows() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s:%s:%s"%r for r in c.execute("select card,worker,state,pid,st from routes order by card")))' "$T/routes.db"; }
fails() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(c.execute("select count(*) from fails").fetchone()[0])' "$T/routes.db"; }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
# rem WORKER CARD STATE RC OUT: change a fake remote route
rem() { python3 -I -c 'import json,sys,os
p=sys.argv[1]; st=json.load(open(p)); a=sys.argv[2:]
r=st[a[0]][a[1]]; r["state"]=a[2]; r["rc"]=None if a[3]=="-" else int(a[3]); r["out"]=a[4]
json.dump(st,open(p,"w"))' "$T/remote.json" "$@"; }
starts() { grep -c " start " "$T/ssh.log"; }

# A: rosters
reset; printf 'local claude2 1\n' >"$T/roster"; cards "$(card 5 Queued)"; r
chk "A1 local roster: old path, no ssh" '[[ $LOG == *"start claude2 5 only="* ]] && [ ! -s "$T/ssh.log" ] && [ "$(rows)" = "5:claude2:running:45:777" ]'
reset; unset ROUTE_REMOTE; cards "$(card 5 Queued)"; r
chk "A2 ROUTE_REMOTE off: roster ignored, ROUTE_WORKERS used" '[[ $OUT == *"claude2: gets #5"* ]] && [ ! -s "$T/ssh.log" ]'
export ROUTE_REMOTE=1
reset; printf '# c\nvps2 claude5 1\nbad line\nvps2 claude6 x\nvps2 claude5 1\n' >"$T/roster"; cards "$(card 5 Queued)"; r
chk "A3 bad and duplicate roster lines skipped" '[[ $OUT == *"roster: line skipped"* ]] && [ "$(grep -c "roster: line skipped" <<<"$OUT")" = 3 ]'

# B: remote start
reset; cards "$(card 5 Queued)"; r
chk "B1 remote start over ssh as ctl, prompt piped" '[[ $SSH == *"vps2 start claude5 5"* ]] && [ "$(cat "$T/prompt-5")" = "PROMPT for claude5 card 5" ] && [[ $LOG == *"start claude5 5 only=1"* ]]'
chk "B1e remote start carries the effort level (#4011)" '[[ $SSH == *"vps2 start claude5 5 low"* ]]'
chk "B2 row holds the remote pid and start time" '[ "$(rows)" = "5:claude5:running:5005:111" ]'
chk "B3 card to Now" '[[ $LOG == *"act now 5 claude5"* ]]'
cards "$(card 5 Now)"; r
chk "B4 start time never compared with local /proc: still running" '[[ $OUT == *"#5 claude5: running (pid 5005)"* ]] && [ "$(rows)" = "5:claude5:running:5005:111" ] && [ "$(starts)" = 1 ]'
mkdir -p "$T/proc/5005"; printf '5005 (a) b) S 1 5005 5005 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 999\n' >"$T/proc/5005/stat"; r
chk "B5 a local process with the same pid and another start time changes nothing" '[[ $OUT == *"running (pid 5005)"* ]]'
reset; cards "$(card 5 Queued)"; touch "$T/refuse-5"; r
chk "B6 start refused here (no plan): no ssh start, no row" '[ "$(starts)" = 0 ] && [ -z "$(rows)" ]'

# C: the run ends
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 0 '{"result":"FLAG: need a decision"}'; r
chk "C1 run ended with FLAG: output fetched, flag saved, card Queued" '[[ $LOG == *"act unlabel 5"* ]] && grep -q "need a decision" "$T/state/flags.jsonl" && [ -z "$(rows)" ] && [ "$(fails)" = 0 ]'
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 0 '{"result":"done"}'
echo '[{"state":"OPEN","url":"u/pull/3","head":"h","fix":"","changes":false}]' >"$T/prs/5"; r
chk "C2 run ended + PR -> review" '[ "$(rows)" = "5:claude5:review:5005:111" ]'
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 0 '{"result":"done"}'; r
chk "C3 run ended, no PR -> a failure" '[[ $OUT == *"ended with no PR (failure 1)"* ]] && [ "$(fails)" = 1 ]'

# D: 137
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 137 ''; r
chk "D1 exit 137: Queued, no failure counted, row freed" '[[ $OUT == *"exit 137"* && $LOG == *"act move 5 Queued"* ]] && [ "$(fails)" = 0 ] && [ -z "$(rows)" ] && [[ $LOG != *unlabel* ]]'
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 1 ''; r
chk "D2 any other rc without PR still counts" '[ "$(fails)" = 1 ]'

# D3 (#1782): rc 137 after the whole 60 min limit is a timeout, not OOM
printf '#!/bin/bash\ncat "$RT/tip" 2>/dev/null || echo 0\n' >"$T/bin/tip"; chmod +x "$T/bin/tip"
export ROUTE_TIP_CMD=$T/bin/tip
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 137 ''; sql "update routes set started=started-3660"; date +%s >"$T/tip"; r
chk "D3 137 after the limit: remote save sent, progress, no failure, not OOM" '[[ $SSH == *"save claude5 5"* && $LOG == *"timed out at the 60 min run limit; save: "*"act move 5 Queued"* && $OUT != *"exit 137"* ]] && [ "$(fails)" = 0 ] && [ -z "$(rows)" ]'
reset; cards "$(card 5 Queued)"; r; cards "$(card 5 Now)"
rem claude5 5 'done' 137 ''; sql "update routes set started=started-3660"; echo 0 >"$T/tip"; r
chk "D4 137 after the limit, nothing pushed: failure with the timeout note" '[[ $OUT == *"ended with no PR (failure 1)"* && $LOG == *"timed out at the 60 min run limit"* ]] && [ "$(fails)" = 1 ]'
rm -f "$T/tip"

# E: host down mid-run, then back
reset; cards "$(card 5 Queued)" "$(card 6 Queued)"; r
cards "$(card 5 Now)" "$(card 6 Queued)"; touch "$T/ssh-down"; : >"$T/log"; r
chk "E1 host down mid-run: row kept, no failure, no note" '[[ $OUT == *"vps2 unreachable"* ]] && [ "$(rows)" = "5:claude5:running:5005:111" ] && [ "$(fails)" = 0 ] && [[ $LOG != *"act note"* ]]'
chk "E2 host down: no card starts anywhere" '[[ $LOG != *start* ]]'
rm -f "$T/ssh-down"; r
chk "E3 host back, run still going: same row, no second copy" '[ "$(rows)" = "5:claude5:running:5005:111" ] && [ "$(starts)" = 1 ]'
touch "$T/ssh-down"; r; rem claude5 5 'done' 0 '{"result":"done"}'; rm -f "$T/ssh-down"
echo '[{"state":"OPEN","url":"u/pull/3","head":"h","fix":"","changes":false}]' >"$T/prs/5"; r
chk "E4 run ended while down: found on return, review" '[[ "$(rows)" == "5:claude5:review:5005:111"* ]]'
# card closed while the host is down: no stop possible, row kept
reset; cards "$(card 5 Queued)"; r; echo "[]" >"$T/cards.json"; touch "$T/ssh-down"; r
chk "E5 card closed while host down: row kept, nothing freed" '[ "$(rows)" = "5:claude5:running:5005:111" ] && [[ $LOG != *"act release"* ]]'
rm -f "$T/ssh-down"; r; r  # #4770: absent once is kept, absent twice stops
chk "E6 host back: stop sent, then freed" '[[ $SSH == *"vps2 stop claude5 5"* ]] && [ -z "$(rows)" ]'

reset; cards "$(card 5 Queued)"; r; echo "[]" >"$T/cards.json"; touch "$T/ssh-stop-down"; r; r  # #4770: second absent tick stops
chk "E7 host drops during stop: run may live, row kept, not freed" '[[ $OUT == *"not stopped"* ]] && [ "$(rows)" = "5:claude5:running:5005:111" ] && [[ $LOG != *"act release"* ]]'

# F: start whose answer is lost (timeout): maybe started
reset; cards "$(card 5 Queued)" "$(card 6 Queued)"; touch "$T/ssh-lost-answer"; r
chk "F1 start timed out: row kept with pid 0, no failure" '[[ $OUT == *"start unanswered"* ]] && [ "$(rows)" = "5:claude5:running:0:0" ] && [ "$(fails)" = 0 ]'
rm -f "$T/ssh-lost-answer"; cards "$(card 5 Now)" "$(card 6 Queued)"; r
chk "F2 next run adopts the run it finds, no second copy" '[[ $OUT == *"late start found"* ]] && [ "$(rows)" = "5:claude5:running:5005:111" ] && [ "$(starts)" = 1 ]'
reset; cards "$(card 5 Queued)"; touch "$T/ssh-start-hang"; r
chk "F3 start timed out and nothing started: row kept pid 0" '[ "$(rows)" = "5:claude5:running:0:0" ]'
rm -f "$T/ssh-start-hang"; r
chk "F4 young pid-0 row, run not seen: waits" '[[ $OUT == *"not seen yet"* ]] && [ "$(starts)" = 1 ]'
sql "update routes set started=started-300"; r
chk "F5 old pid-0 row, run never appeared: freed, no failure" '[[ $OUT == *"never appeared"* ]] && [ "$(fails)" = 0 ] && [ -z "$(rows)" ]'

# G: timeouts
reset; cards "$(card 5 Queued)"; r; touch "$T/ssh-hang"; cards "$(card 5 Now)"
SECONDS=0; r
chk "G1 hanging ssh: timeout, host treated as down, row kept" '[[ $OUT == *"unreachable"* ]] && [ "$(rows)" = "5:claude5:running:5005:111" ] && [ $SECONDS -lt 20 ]'

# H: MAXCONC and the roster's two workers on one host
reset; printf 'vps2 claude5 1\nvps2 claude6 1\n' >"$T/roster"; cards "$(card 5 Queued)" "$(card 6 Queued)"; r
chk "H1 MAXCONC 1: one run on the host" '[ "$(starts)" = 1 ] && [[ $OUT == *"at its limit"* ]]'
reset; printf 'vps2 claude5 1\nvps2 claude6 2\n' >"$T/roster"; cards "$(card 5 Queued)" "$(card 6 Queued)"; r
chk "H2 MAXCONC 2: both start" '[ "$(starts)" = 2 ]'

# I: orphans, stop-all
reset; cards "$(card 5 Queued)"; r; sql "delete from routes"; cards "$(card 5 Now)"; r
chk "I1 remote run no row knows: stopped" '[[ $OUT == *"leftover claude5 run on vps2"* && $SSH == *"vps2 stop claude5 5"* ]]'
reset; cards "$(card 5 Queued)"; r; touch "$T/ssh-down"; r --stop-all
chk "I2 stop-all, host down: exit 1, row kept, says so" '[ $RC = 1 ] && [[ $OUT == *"vps2: unreachable, NOT stopped"* ]] && [ "$(rows)" = "5:claude5:running:5005:111" ]'
rm -f "$T/ssh-down"; r --stop-all
chk "I3 stop-all, host up: stop sent, row freed, exit 0" '[ $RC = 0 ] && [[ $SSH == *"vps2 stop claude5 5"* ]] && [ -z "$(rows)" ]'

# #630: stop-all saves the remote worker's work before the stop
J=$T/state/claude-work.log
# #779: NOT SAVED alerts queued (secretary lines)
alerts() { grep -c "^add-local alert #5: worker claude5 stopped, work NOT SAVED" "$T/sec.log"; }
reset; rm -f "$J"; cards "$(card 5 Queued)"; r; r --stop-all
chk "M1 save sent before stop, journal has the result" '[ $RC = 0 ] && [[ $SSH == *"save claude5 5"*"stop claude5 5"* ]] && grep -q "stopped; work: saved: committed" "$J" && [ "$(alerts)" = 0 ]'
chk "M2 journal never says remote: not saved" '! grep -q "remote: not saved" "$J"'
reset; rm -f "$J"; cards "$(card 5 Queued)"; r; touch "$T/ssh-save-fail"; r --stop-all
chk "M3 save fails: journalled, still stopped and freed" '[ $RC = 0 ] && [[ $SSH == *"stop claude5 5"* ]] && grep -q "work: NOT SAVED (failed: push)" "$J" && [ -z "$(rows)" ] && [ "$(alerts)" = 1 ] && grep -q "failed: push. Uncommitted work may be lost. See RCA 0028." "$T/sec.log"'
cards "$(card 5 Queued)"; r; r --stop-all
chk "M3b same card, worker, reason again: no second alert" '[ $RC = 0 ] && [ "$(grep -c "NOT SAVED (failed: push)" "$J")" = 2 ] && [ "$(alerts)" = 1 ]'
reset; rm -f "$J"; cards "$(card 5 Queued)"; r; touch "$T/ssh-save-old"; r --stop-all
chk "M4 old worker-ctl refuses save: journalled, still stopped" '[ $RC = 0 ] && grep -q "NOT SAVED (worker-ctl: bad command)" "$J" && [[ $SSH == *"stop claude5 5"* ]] && [ "$(alerts)" = 1 ]'
reset; rm -f "$J"; cards "$(card 5 Queued)"; r; touch "$T/ssh-save-down"; r --stop-all
chk "M5 host drops at save: journalled, stop still tried" '[[ $SSH == *"stop claude5 5"* ]] && grep -q "NOT SAVED" "$J" && [ "$(alerts)" = 1 ]'
reset; rm -f "$J"; cards "$(card 5 Queued)"; r; touch "$T/ssh-save-fail" "$T/sec-fail"; r --stop-all
chk "M6 secretary fails: printed, still stopped and freed" '[ $RC = 0 ] && [[ $OUT == *"NOT SAVED alert not queued"* ]] && [[ $SSH == *"stop claude5 5"* ]] && [ -z "$(rows)" ] && [ "$(alerts)" = 0 ]'
rm -f "$T/sec-fail"; cards "$(card 5 Queued)"; r; r --stop-all
chk "M7 failed alert is retried at the next such stop" '[ "$(alerts)" = 1 ]'

# #625: stop-one keeps review rows; the user manager is no stray
reset; cards "$(card 5 Queued)"; r
sql "INSERT INTO routes(card,worker,started,pid,state,pr,st,miss) VALUES(6,'claude5',1,0,'review','u',0,0)"
printf 'claude5 11 5 systemd\nclaude5 12 5 (sd-pam)\nclaude5 13 5 dbus-broker-lau\nclaude5 14 5 dbus-broker\nclaude5 15 5 sleep\n' >"$T/sweep.txt"
r --stop-one claude5
chk "L1 stop-one stops the running row only" '[[ $SSH == *"vps2 stop claude5 5"* && $SSH != *"stop claude5 6"* ]]'
chk "L2 review row kept, agent kept" '[ "$(rows)" = "6:claude5:review:0:0" ]'
chk "L3 no act release for the review card" '[[ $LOG != *"release 6"* ]]'
chk "L4 user manager not reported" '[[ $OUT != *" 11 5 systemd"* && $OUT != *"sd-pam"* && $OUT != *"dbus-broker"* ]]'
chk "L5 real stray still reported" '[[ $OUT == *"stray process (not in a route): claude5 15 5 sleep"* ]]'
r --stop-one claude5
chk "L6 same stray next tick: not repeated (#1570)" '[[ $OUT != *"stray process"* ]]'
printf 'claude5 16 6 sleep\n' >"$T/sweep.txt"
r --stop-one claude5
chk "L7 new pid is reported" '[[ $OUT == *"claude5 16 6 sleep"* ]]'
rm -f "$T/sweep.txt"

# J: dry run touches nothing remote that changes state
reset; cards "$(card 5 Queued)"; r --dry-run
chk "J1 dry-run: no ssh start, no row" '[ "$(starts)" = 0 ] && [ -z "$(rows)" ]'

# K: #1227 a P0 gives a remote worker the notice and the grace, like a local one
reset; rm -f "$T/aw.log"; cards "$(card 5 Queued)"; r
cards "$(card 5 Now)" "$(card 9 Queued | sed "s/\"worker-ok\"/\"worker-ok\",\"security-alert\"/")"; printf '{"card":9,"when":1}' >"$T/state/P0"
ROUTE_P0_GRACE_S=60 r
chk "K1 notice sent over ssh, grace file, not stopped yet" '[[ $SSH == *"vps2 notice claude5 9"* ]] && [[ $SSH != *"stop claude5 5"* ]] && [[ $SSH != *"save claude5 5"* ]] && [ -s "$T/state/P0-grace/claude5" ] && [ -e "$T/state/P0-notice/claude5" ] && [ ! -e "$T/aw.log" ]'
python3 -I -c 'import json,sys; p=sys.argv[1]; g=json.load(open(p)); g["until"]=1; json.dump(g,open(p,"w"))' "$T/state/P0-grace/claude5"
ROUTE_P0_GRACE_S=60 r
chk "K2 after grace: saved, then stopped, row freed" '[[ $SSH == *"save claude5 5"*"stop claude5 5"* ]] && [[ "$(rows)" != *"5:claude5"* ]]'
chk "K3 notice cleared on the host when the row is freed" '[[ $SSH == *"vps2 notice-clear claude5"* ]] && [ ! -e "$T/state/P0-notice/claude5" ]'
reset; rm -f "$T/state/P0"; cards "$(card 5 Queued)"; r
cards "$(card 5 Now)" "$(card 9 Queued | sed "s/\"worker-ok\"/\"worker-ok\",\"security-alert\"/")"; : >"$T/ssh-notice-fail"; printf '{"card":9,"when":1}' >"$T/state/P0"; ROUTE_P0_GRACE_S=60 r
chk "K4 notice call fails: only a warning, grace still starts" '[[ $OUT == *"WARNING: P0 notice for claude5 not written"* ]] && [ -s "$T/state/P0-grace/claude5" ]'
rm -f "$T/state/P0" "$T/ssh-notice-fail"

# L: #623 an exam run (card id 9xxxxxxxx, tools/run-worker-exam) is not an orphan
reset; cards "$(card 5 Queued)"; r; sql "delete from routes"
python3 -I -c 'import json,sys
p=sys.argv[1]; st=json.load(open(p)); st["claude5"]["900000007"]=dict(pid=77,start=1,state="running",rc=None)
json.dump(st,open(p,"w"))' "$T/remote.json"; cards "$(card 5 Now)"; r
chk "L1 exam run 900000007 not stopped, a real orphan still is" '[[ $SSH != *"stop claude5 900000007"* && $SSH == *"vps2 stop claude5 5"* ]]'

# M: #717 remote worker status saved for the app
export ROUTE_REMOTE_STATUS_DIR=$T/rs
reset; rm -rf "$T/rs"; cards "$(card 5 Queued)"
printf '{"name":"claude5","time":1765800000.5,"text":"Running tests","extra":"x"}' >"$T/ssh-status-claude5"; r
chk "M1 remote status saved: name,time,text only, dir 0700" '[ "$(python3 -I -c "import json,sys;print(json.dumps(json.load(open(sys.argv[1])),sort_keys=True))" "$T/rs/claude5.json")" = "{\"name\": \"claude5\", \"text\": \"Running tests\", \"time\": 1765800000.5}" ] && [ "$(stat -c %a "$T/rs")" = 700 ]'
reset; rm -rf "$T/rs" "$T"/ssh-status-*; cards "$(card 5 Queued)"; r
chk "M2 no status in the answer: nothing written" '[ ! -e "$T/rs/claude5.json" ]'
printf '{"name":"../evil","time":1,"text":"x"}' >"$T/ssh-status-claude5"; r
chk "M3 bad name or garbage ignored" '[ -z "$(ls -A "$T/rs" 2>/dev/null)" ]'
printf 'garbage' >"$T/ssh-status-claude5"; r
chk "M3b garbage ignored" '[ -z "$(ls -A "$T/rs" 2>/dev/null)" ]'
rm -f "$T"/ssh-status-*

# O: #827 remote host cpu/ram/disk saved for the app
export ROUTE_HOST_STATS_DIR=$T/hs
hsj() { python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));d.pop('time');print(json.dumps(d,sort_keys=True))" "$T/hs/VPS2.json"; }
reset; rm -rf "$T/hs"; printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"; cards "$(card 5 Queued)"
printf '{"cpu":12,"ram":40.4,"disk":55,"x":9,"mem_avail_mb":5}' >"$T/ssh-host-claude5"; r
chk "O1 host stats saved as VPS2 (local not counted), 3 fields + time" '[ "$(hsj)" = "{\"cpu\": 12, \"disk\": 55, \"label\": \"VPS2\", \"ram\": 40}" ] && [ "$(stat -c %a "$T/hs")" = 700 ]'
reset; rm -rf "$T/hs"; printf '{"cpu":"x","ram":101,"disk":true}' >"$T/ssh-host-claude5"; r
chk "O2 junk values dropped" '[ "$(hsj)" = "{\"label\": \"VPS2\"}" ]'
reset; rm -rf "$T/hs"; rm -f "$T"/ssh-host-*; r
chk "O3 no host in the answer: nothing written" '[ ! -e "$T/hs" ]'
rm -f "$T"/ssh-host-*

# N: #797 this server's load stops local workers only
host() { printf 'MemTotal: 2000000 kB\nMemAvailable: %s kB\n' "$1" >"$T/meminfo"; echo "$2 0.1 0.1 1/100 1" >"$T/loadavg"; }
reset; printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"; cards "$(card 5 Queued)" "$(card 6 Queued)"; host 1500000 50; r
chk "N1 load 50: remote claude5 starts" '[[ $SSH == *"vps2 start claude5"* ]] && [ "$(starts)" = 1 ]'
chk "N2 load 50: local claude2 does not, reason names local" '[[ $LOG != *"start claude2"* ]] && [[ $OUT == *"claude2: local busy: load high (50.0)"* ]]'
reset; printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"; cards "$(card 5 Queued)" "$(card 6 Queued)"; host 100000 0.1; r
chk "N3 low local memory: same, remote starts" '[[ $SSH == *"vps2 start claude5"* ]] && [[ $OUT == *"local busy: low on memory"* ]] && [[ $LOG != *"start claude2"* ]]'
reset; printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"; cards "$(card 5 Queued)" "$(card 6 Queued)"; host 1500000 0.1
export ROUTE_MAX_5H=80; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r; unset ROUTE_MAX_5H
chk "N4 account limits still stop everyone" '[[ $OUT == *"limits high"* ]] && [ "$(starts)" = 0 ] && [[ $LOG != *"start claude2"* ]]'
host 1500000 0.1

# P: #993 a browser-check card only goes to a host with RAM for it
# (CHECK_MIN_MB 800 + 400 = 1200 MB; local fake MemTotal 1953 MB)
bl() { cat "$T/browser.log" 2>/dev/null; }
pr() { reset; rm -f "$T"/browser-* "$T/browser.log" "$T/hb.json"; printf "%b" "$1" >"$T/roster"; }
memh() { printf '{"cpu":1,"ram":50,"disk":10,"mem_mb":%s}' "$1" >"$T/ssh-host-claude5"; }
pr 'vps2 claude5 1\n'; memh 955; touch "$T/browser-5"; cards "$(card 5 Queued)"; r
chk "P1 small remote host + browser card: not assigned, logged" '[ "$(starts)" = 0 ] && [[ $OUT == *"#5 held for claude5: host too small for the browser check (955 MB < 1200)"* ]]'
chk "P2 why-code J in the heartbeat" 'grep -q "\"J\": \[1, \[5\]\]" "$T/hb.json"'
pr 'vps2 claude5 1\n'; memh 955; touch "$T/browser-5"; cards "$(card 5 Queued)" "$(card 6 Queued)"; r
chk "P3 small host: card with no browser need assigned" '[[ $SSH == *"vps2 start claude5 6"* ]] && [ "$(starts)" = 1 ]'
pr 'vps2 claude5 1\nlocal claude2 1\n'; memh 955; touch "$T/browser-5"; cards "$(card 5 Queued)"; r
chk "P4 browser card skips small remote, local worker gets it" '[ "$(starts)" = 0 ] && [[ $LOG == *"start claude2 5 only="* ]]'
pr 'vps2 claude5 1\n'; memh 4000; touch "$T/browser-5"; cards "$(card 5 Queued)"; r
chk "P5 big remote host: browser card assigned, no lookup" '[[ $SSH == *"vps2 start claude5 5"* ]] && [ -z "$(bl)" ]'
pr 'vps2 claude5 1\n'; rm -f "$T"/ssh-host-*; touch "$T/browser-5"; cards "$(card 5 Queued)"; r
chk "P6 remote RAM unknown (old worker-launch): held" '[ "$(starts)" = 0 ] && [[ $OUT == *"(unknown MB < 1200)"* ]]'
pr 'vps2 claude5 1\n'; memh 955; echo fail >"$T/browser-5"; cards "$(card 5 Queued)"; r
chk "P7 lookup fails: held (fail closed)" '[ "$(starts)" = 0 ] && [[ $OUT == *"#5 held for claude5"* ]]'
pr 'vps2 claude5 1\n'; memh 955; cards '{"number":5,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":[],"title":"Fix the browser check"}'; r
chk "P8 title names it: held with no lookup" '[ "$(starts)" = 0 ] && [ -z "$(bl)" ] && [[ $OUT == *"#5 held for claude5"* ]]'
pr 'vps2 claude5 1\n'; memh 955; touch "$T/browser-5"; cards "$(card 5 Queued)"; CHECK_MIN_MB=500 r
chk "P9 CHECK_MIN_MB=500: 955 >= 900, assigned" '[[ $SSH == *"vps2 start claude5 5"* ]]'
rm -f "$T"/ssh-host-* "$T"/browser-*

# Q: #1217 a this-host card runs on a local worker only
th() { printf '{"number":%s,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok","this-host"]}' "$1"; }
pr 'vps2 claude5 1\n'; cards "$(th 5)"; r
chk "Q1 this-host card, only a remote worker: stays Queued, logged" '[ "$(starts)" = 0 ] && [[ $SSH != *"start claude5"* ]] && [[ $OUT == *"#5 this-host: local only"* ]]'
chk "Q2 why-code K in the heartbeat" 'grep -q "\"K\": \[1, \[5\]\]" "$T/hb.json"'
pr 'vps2 claude5 1\nlocal claude2 1\n'; cards "$(th 5)"; r
chk "Q3 this-host card, local worker free: starts there" '[[ $LOG == *"start claude2 5 only="* ]] && [[ $SSH != *"start claude5"* ]]'
pr 'vps2 claude5 1\n'; cards "$(card 5 Queued)"; r
chk "Q4 plain card still goes remote" '[[ $SSH == *"vps2 start claude5 5"* ]]'
pr 'vps2 claude5 1\nlocal claude2 1\n'; cards "$(th 5)" "$(card 6 Queued)"; r
chk "Q5 local worker takes the this-host card, remote the plain one" '[[ $LOG == *"start claude2 5 only="* ]] && [[ $SSH == *"vps2 start claude5 6"* ]]'

echo "---"; echo "passed $P, failed $F"
[ "$F" = 0 ]
