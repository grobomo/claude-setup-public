#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2120  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline test for #3775: a card with the label remote-host goes only to remote
# workers (mirror of this-host, #1217). Fake workers: claude2 local, claude5 remote.
# S=path overrides the router (mutation checks).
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
printf '#!/bin/bash\nexit 0\n' >"$T/bin/unblock"; chmod +x "$T/bin/unblock"; export ROUTE_UNBLOCK_CMD=$T/bin/unblock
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
rh() { printf '{"number":%s,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok","remote-host"%s]}' "$1" "$2"; }
pr() { reset; rm -f "$T/hb.json"; printf "%b" "$1" >"$T/roster"; }
BOTH='local claude2 1\nvps2 claude5 1\n'

# R: assign
pr "$BOTH"; cards "$(rh 5)"; r
chk "R1 assign: claude5 starts the remote-host card" '[[ $SSH == *"vps2 start claude5 5"* ]]'
chk "R2 assign: claude2 never starts it" '[[ $LOG != *"start claude2"* ]]'
chk "R3 logged once" '[ "$(grep -c "#5 remote-host: remote only" <<<"$OUT")" = 1 ]'
pr 'local claude2 1\n'; cards "$(rh 5)"; r
chk "R4 only a local worker: stays Queued, logged once" '[ -z "$(grep "start claude2" "$T/log")" ] && [ "$(grep -c "#5 remote-host: remote only" <<<"$OUT")" = 1 ]'
chk "R5 why-code L lists the card for claude2" 'grep -q "\"L\": \[1, \[5\]\]" "$T/hb.json"'
pr "$BOTH"; cards "$(card 5 Queued)" "$(card 6 Queued)"; r
chk "R6 no host label: either worker takes the cards" '[[ $LOG == *"start claude2"* ]] && [[ $SSH == *"vps2 start claude5"* ]] && [[ $OUT != *"remote-host"* ]]'
pr 'local claude2 1\n'; cards "$(card 5 Queued)"; r
chk "R7 no host label, local only: claude2 starts" '[[ $LOG == *"start claude2 5 only="* ]]'

# P0 borrow: claude2 and claude5 stood by for 20 min, no P0 card startable
p0() { printf '{"card":1728,"when":%s}' "$(date +%s)" >"$T/state/P0"
  printf '{"claude2":%s,"claude5":%s}' "$(($(date +%s) - 1200))" "$(($(date +%s) - 1200))" >"$T/state/p0-standby-seen.json"; }
pr "$BOTH"; p0; cards "$(rh 5)"; r
chk "B1 no P0 borrow (#4453): claude5 does not start the remote-host card" '[[ $SSH != *"start claude5 5"* ]]'
chk "B2 P0 borrow: claude2 never starts it" '[[ $LOG != *"start claude2"* ]]'
pr "$BOTH"; p0; cards "$(card 5 Queued)"; r
chk "B3 no P0 borrow control (#4453): a plain card is not borrowed" '[[ $LOG != *"start claude2 5"* && $SSH != *"start claude5 5"* ]]'

# spare assign-card overflow: claude6 (remote) is assigned to #100 and busy on it
ov() { pr "$1"; p0; mkdir -p "$T/state/ASSIGN"; echo 100 >"$T/state/ASSIGN/claude6"
  printf 'vps2 claude6 1\n' >"$T/roster"; cards "$(card 100 Queued)"; r
  printf "%b" "$1" >"$T/roster"; shift; cards "$(card 100 Now)" "$@"; r; }
ASGL=',"assign-of-100"'
ov 'local claude2 1\nvps2 claude6 1\n' "$(rh 101 "$ASGL")" "$(rh 102 "$ASGL")" "$(rh 103 "$ASGL")"
chk "O1 overflow: claude2 never starts a remote-host assign card" '[[ $LOG != *"start claude2 10"* ]]'
ov 'local claude2 1\nvps3 claude5 1\nvps2 claude6 1\n' "$(rh 101 "$ASGL")" "$(rh 102 "$ASGL")" "$(rh 103 "$ASGL")"
chk "O2 overflow: claude5 starts one" '[[ $SSH == *" start claude5 10"* && $LOG != *"start claude2 10"* ]]'
ov 'local claude2 1\nvps2 claude6 1\n' "$(card 101 Queued | sed 's/"worker-ok"/"worker-ok","assign-of-100"/')" "$(card 102 Queued | sed 's/"worker-ok"/"worker-ok","assign-of-100"/')" "$(card 103 Queued | sed 's/"worker-ok"/"worker-ok","assign-of-100"/')"
chk "O3 overflow control: claude2 takes a plain spare assign card" '[[ $LOG == *"start claude2 10"* ]]'

echo "---"; echo "passed $P, failed $F"
[ "$F" = 0 ]
