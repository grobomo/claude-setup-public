#!/bin/bash
# Offline tests for tools/stop-all-claude (#250). Router,
# systemctl and /proc are fakes; tmux is real on a private
# socket. S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/stop-all-claude"}
T=$(mktemp -d); SOCK=sa$$
trap 'tmux -L $SOCK kill-server 2>/dev/null; rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export STATE_DIR=$T/state TMUX_SOCKET=$SOCK WORK_SESSION=work
export ROUTE_CMD=$T/route SYSTEMCTL=$T/sysctl PROC=$T/proc
export CLAUDE_LOCK=$T/lock STEP_SLEEP=0.1 SHIP_WAIT=1 LEADER_WAIT=1 LOCK_WAIT=1 RT=$T
# #2064: wait for the tool to be in its ship wait (a fixed sleep
# raced the start-up time on a busy runner)
inwait() { for _ in $(seq 600); do grep -q "${1:-ship finishing}" "$STATE_DIR/stop-all.status" "$STATE_DIR/STOP-ONE/boss.status" 2>/dev/null && return; sleep 0.05; done; }
# fake router: logs what it saw when called
cat >"$T/route" <<'X'
#!/bin/bash
s=no; [ -e "$STATE_DIR/STOP-ALL" ] && s=yes
t=no; tmux -L "$TMUX_SOCKET" has-session -t work 2>/dev/null && t=yes
echo "route $* switch=$s session=$t" >>"$RT/log"
rm -rf "$RT/proc/leader"
exit "$(cat "$RT/route.rc" 2>/dev/null || echo 0)"
X
cat >"$T/sysctl" <<'X'
#!/bin/bash
echo "sysctl $*" >>"$RT/log"
exit "$(cat "$RT/sys.rc" 2>/dev/null || echo 0)"
X
chmod +x "$T/route" "$T/sysctl"
proc() { d=$T/proc/$1; mkdir -p "$d"; shift; printf '%s\0' "$@" >"$d/cmdline"; }
reset() { rm -rf "$T/proc" "$T/log" "$T/route.rc" "$T/sys.rc" "$STATE_DIR"
  mkdir -p "$T/proc" "$STATE_DIR"; tmux -L $SOCK kill-server 2>/dev/null
  for _ in $(seq 100); do tmux -L $SOCK ls >/dev/null 2>&1 || break; sleep 0.05; done
  tmux -L $SOCK new-session -d -s work sleep 600
  for _ in $(seq 100); do alive && break; sleep 0.05; done; }
run() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log" 2>/dev/null); }
st() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["state"],d.get("by",""))' "$STATE_DIR/stop-all.status"; }
alive() { tmux -L $SOCK has-session -t work 2>/dev/null; }

reset; proc leader bash /x/as-worker claude2 route-5; run --by phone
chk "A1 order: switch set, session alive at router call" '[[ $LOG == "route --stop-all switch=yes session=yes"* ]]'
chk "A2 session killed, scopes stopped, exit 0" '[ $RC = 0 ] && ! alive && [[ $LOG == *"sysctl stop claude-work-tmux-*.scope"* ]]'
chk "A3 status stopped by phone" '[ "$(st)" = "stopped phone" ] && grep -q " by phone" "$STATE_DIR/STOP-ALL"'
chk "A3b stop and result are lines in claude-work.log (#326)" 'grep -q "stop requested by phone" "$STATE_DIR/claude-work.log" && grep -q "stop-all: stopped by phone" "$STATE_DIR/claude-work.log"'
reset; echo 1 >"$T/route.rc"; run
chk "A4 router fails -> exit 1, session kept" '[ $RC = 1 ] && alive && [ "$(st)" = "failed cli" ] && [ -e "$STATE_DIR/STOP-ALL" ]'
reset; proc 77 bash /x/as-worker claude3 route-9; run
chk "A5 leftover leader -> exit 1, session kept" '[ $RC = 1 ] && alive && [[ $OUT == *"leader(s) left: [77]"* ]]'
reset; proc 78 grep as-worker route-9; proc 79 /usr/bin/python3 -I /x/tools/ship; run
chk "A6 ship over SHIP_WAIT -> exit 1, Claude kept" '[ $RC = 1 ] && alive && [[ $OUT == *"ship still running"* ]]'
reset; proc 79 /usr/bin/python3 -I /x/tools/ship; (inwait; sleep 0.3; rm -rf "$T/proc/79") & SHIP_WAIT=5 run; wait
chk "A7 ship that ends: waited, then stopped" '[ $RC = 0 ] && ! alive && [[ $OUT == *"ship finishing"* ]]'
reset; proc 80 grep tools/ship; proc 81 less /x/tools/ship; proc 82 python3 x.py tools/ship; run
chk "A8 grep for ship is not a ship" '[ $RC = 0 ] && [[ $OUT != *"ship finishing"* ]]'
reset; proc 83 /x/tools/ship push; run
chk "A8b direct exec of tools/ship counts" '[ $RC = 1 ] && [[ $OUT == *"ship still running"* ]]'
reset; python3 -I -c 'import fcntl,sys,time
f=open(sys.argv[1],"w");fcntl.flock(f,fcntl.LOCK_EX);open(sys.argv[2],"w").close();time.sleep(20)' "$T/lock" "$T/locked" &
HP=$!; for _ in $(seq 50); do [ -e "$T/locked" ] && break; sleep 0.1; done
run; kill $HP 2>/dev/null; wait $HP 2>/dev/null; rm -f "$T/locked"
chk "A9 lock still held -> failed, exit 1" '[ $RC = 1 ] && [ "$(st)" = "failed cli" ] && [[ $OUT == *"lock still held"* ]]'
# resume
reset; : >"$STATE_DIR/STOP-ALL"; : >"$STATE_DIR/ALERT-claude-work"; run --resume --by phone
chk "R1 resume: switch+alert gone, RESUME written" '[ $RC = 0 ] && [ ! -e "$STATE_DIR/STOP-ALL" ] && [ ! -e "$STATE_DIR/ALERT-claude-work" ] && [ -e "$STATE_DIR/RESUME" ]'
chk "R2 resume starts claude-work once" '[ "$LOG" = "sysctl start --no-block claude-work.service" ] && [ "$(st)" = "resumed phone" ]'
chk "R2b resume is a line in claude-work.log (#326)" 'grep -q "stop-all: resumed by phone" "$STATE_DIR/claude-work.log"'
# #275: Resume during a ship is queued, not refused
reset; : >"$STATE_DIR/STOP-ALL"; proc 79 /usr/bin/python3 -I /x/tools/ship
(inwait "resume queued"; sleep 0.1; [ -e "$STATE_DIR/STOP-ALL" ] && echo on >"$T/mid"; [ -e "$T/log" ] && echo started >>"$T/mid"; rm -rf "$T/proc/79") &
run --resume --by phone; wait
chk "R3 resume during ship: switch off at once" '[ ! -e "$T/mid" ] && [ $RC = 0 ]'
chk "R3b queued, then starts claude-work after ship" '[[ $OUT == *"resume queued"* ]] && [ "$LOG" = "sysctl start --no-block claude-work.service" ] && [ "$(st)" = "resumed phone" ]'
reset; : >"$STATE_DIR/STOP-ALL"; proc 79 /usr/bin/python3 -I /x/tools/ship; RESUME_WAIT=1 run --resume
chk "R3c ship outlasts RESUME_WAIT -> failed, switch off, no start" '[ $RC = 1 ] && [ ! -e "$STATE_DIR/STOP-ALL" ] && [ -z "$LOG" ] && [[ $OUT == *"tap Resume again"* ]]'
# #275: a stop waiting on a ship stands down after Resume
reset; proc 79 /usr/bin/python3 -I /x/tools/ship
(inwait; rm -f "$STATE_DIR/STOP-ALL"; sleep 0.3; rm -rf "$T/proc/79") &
SHIP_WAIT=5 run; wait
chk "A10 Resume during stop's ship wait -> Claude kept" '[ $RC = 0 ] && alive && [ "$(st)" = "resumed cli" ] && [[ $LOG != *"scope"* ]]'
reset; : >"$STATE_DIR/STOP-ALL"; echo 5 >"$T/sys.rc"; run --resume
chk "R4 start fails -> failed, exit 1" '[ $RC = 1 ] && [ "$(st)" = "failed cli" ]'
# args
reset; run --by 'a;b'; R1=$RC; run --by; R2=$RC; run --bogus; R3=$RC
chk "B1 bad --by / unknown arg -> exit 2, nothing done" '[ $R1$R2$R3 = 222 ] && [ -z "$LOG" ] && [ ! -e "$STATE_DIR/STOP-ALL" ] && alive'
# --only NAME (#330)
sto() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["state"],d.get("by",""))' "$STATE_DIR/STOP-ONE/$1.status"; }
export MANAGER_NAME=boss
reset; proc 90 bash /x/as-worker claude2 route-5; run --only claude3 --by phone
chk "O1 worker: switch, router --stop-one, session kept, STOP-ALL untouched" '[ $RC = 0 ] && [[ $LOG == "route --stop-one claude3"* ]] && [ -e "$STATE_DIR/STOP-ONE/claude3" ] && [ ! -e "$STATE_DIR/STOP-ALL" ] && alive && [ "$(sto claude3)" = "stopped phone" ]'
reset; proc 91 bash /x/as-worker claude3 route-9; run --only claude3
chk "O2 leftover leader of that worker -> exit 1" '[ $RC = 1 ] && [[ $OUT == *"leader(s) left: [91]"* ]]'
reset; proc 92 bash /x/as-worker claude2 route-9; run --only claude3
chk "O3 another worker's leader is not mine" '[ $RC = 0 ]'
reset; proc 79 /usr/bin/python3 -I /x/tools/ship; run --only claude3
chk "O4 worker stop does not wait for a ship" '[ $RC = 0 ] && [[ $OUT != *"ship"* ]]'
reset; run --only boss --by phone
chk "O5 manager: no router, session killed, lock free" '[ $RC = 0 ] && ! alive && [[ $LOG != *route* && $LOG == *"scope"* ]] && [ "$(sto boss)" = "stopped phone" ]'
reset; proc 79 /usr/bin/python3 -I /x/tools/ship; run --only boss
chk "O6 manager: ship over SHIP_WAIT -> exit 1, session kept" '[ $RC = 1 ] && alive && [[ $OUT == *"ship still running"* ]]'
reset; proc 79 /usr/bin/python3 -I /x/tools/ship; (inwait; sleep 0.3; rm -rf "$T/proc/79") & SHIP_WAIT=5 run --only boss; wait
chk "O7 manager: waits for the ship, then stops" '[ $RC = 0 ] && ! alive && [[ $OUT == *"ship finishing"* ]]'
reset; echo 1 >"$T/route.rc"; run --only claude3
chk "O8 router fails -> exit 1" '[ $RC = 1 ] && [ "$(sto claude3)" = "failed cli" ]'
reset; mkdir -p "$STATE_DIR/STOP-ONE"; : >"$STATE_DIR/STOP-ONE/claude3"; run --only claude3 --resume --by phone
chk "O9 worker resume: switch gone, nothing started" '[ $RC = 0 ] && [ ! -e "$STATE_DIR/STOP-ONE/claude3" ] && [ -z "$LOG" ] && [ "$(sto claude3)" = "resumed phone" ]'
reset; mkdir -p "$STATE_DIR/STOP-ONE"; : >"$STATE_DIR/STOP-ONE/boss"; : >"$STATE_DIR/STOP-ALL"; run --only boss --resume
chk "O10 manager resume: starts claude-work once, STOP-ALL kept" '[ $RC = 0 ] && [ ! -e "$STATE_DIR/STOP-ONE/boss" ] && [ -e "$STATE_DIR/STOP-ALL" ] && [ "$LOG" = "sysctl start --no-block claude-work.service" ]'
reset; run --only 'a;b'; R1=$RC; run --only; R2=$RC
chk "O11 bad --only -> exit 2, nothing done" '[ $R1$R2 = 22 ] && [ -z "$LOG" ] && alive'
unset MANAGER_NAME
# #470: remote workers from the roster, fake ssh (no network)
cat >"$T/ssh" <<'X'
#!/bin/bash
h=${1#*@}; echo "ssh $1 $2" >>"$RT/log"
[ -e "$RT/down.$h" ] && exit 255
u=${2#stop }; cat "$RT/ssh.$u" 2>/dev/null
exit "$(cat "$RT/ssh.$u.rc" 2>/dev/null || echo 0)"
X
chmod +x "$T/ssh"
unset ROUTE_REMOTE; export ROUTE_SSH=$T/ssh ROUTE_ROSTER=$T/roster
printf 'local claude2 3\nexample.com claude5 1\nexample.com claude6 1\nexample.org claude7 1\n' >"$T/roster"
hosts() { python3 -I -c 'import json,sys;print("|".join(json.load(open(sys.argv[1])).get("hosts",[])))' "$STATE_DIR/stop-all.status"; }
rclean() { rm -f "$T"/ssh.* "$T"/down.*; }
reset; rclean; run
chk "H1 ROUTE_REMOTE unset: no ssh call, no host lines" '[ $RC = 0 ] && [[ $LOG != *ssh* ]] && [ -z "$(hosts)" ] && ! alive'
reset; rclean; echo 'local claude2 3' >"$T/roster.l"; ROUTE_REMOTE=1 ROUTE_ROSTER=$T/roster.l run
chk "H2 local-only roster: no ssh call, stopped" '[ $RC = 0 ] && [[ $LOG != *ssh* ]] && [ "$(st)" = "stopped cli" ] && ! alive'
reset; rclean; printf '41 stopped\n' >"$T/ssh.claude5"; printf '42 killed\n43 gone\n' >"$T/ssh.claude6"; ROUTE_REMOTE=1 run --by phone
chk "H3 remote ok: stop per worker, before the router" '[[ $LOG == "ssh ctl@example.com stop claude5"$'"'\n'"'"ssh ctl@example.com stop claude6"$'"'\n'"'"ssh ctl@example.org stop claude7"$'"'\n'"'"route --stop-all"* ]]'
chk "H3b one line per host, N counts stopped+killed" '[ "$(hosts)" = "example.com: stopped 2|example.org: stopped 0" ] && [[ $OUT == *"example.com: stopped 2"* ]]'
chk "H3c all stopped, exit 0, lines in claude-work.log" '[ $RC = 0 ] && [ "$(st)" = "stopped phone" ] && ! alive && grep -q "stop-all: example.org: stopped 0" "$STATE_DIR/claude-work.log"'
reset; rclean; : >"$T/down.example.com"; printf '9 stopped\n' >"$T/ssh.claude7"; echo 1 >"$T/route.rc"; proc leader bash /x/as-worker claude2 route-5; ROUTE_REMOTE=1 run
chk "H4 host down: unreachable, other host still stopped" '[ "$(hosts)" = "example.com: unreachable|example.org: stopped 1" ]'
chk "H4b host down: local workers and session still stopped, exit 1" '[ $RC = 1 ] && [[ $LOG == *"route --stop-all"* ]] && [ ! -e "$T/proc/leader" ] && ! alive && [ "$(st)" = "stopped cli" ]'
chk "H4c down host: one ssh try per host, not per worker" '[ "$(grep -c "ssh ctl@example.com" "$T/log")" = 1 ]'
reset; rclean; echo 1 >"$T/route.rc"; ROUTE_REMOTE=1 run
chk "H5 router fails with every host up: still a failure" '[ $RC = 1 ] && alive && [ "$(st)" = "failed cli" ]'
reset; rclean; echo 2 >"$T/ssh.claude6.rc"; ROUTE_REMOTE=1 run
chk "H6 worker-ctl refusal: shown, exit 1, local stopped" '[ $RC = 1 ] && [[ "$(hosts)" == "example.com: stopped 0; claude6 refused (rc 2)|"* ]] && ! alive'
reset; rclean; MANAGER_NAME=boss ROUTE_REMOTE=1 run --only claude3
chk "H7 --only: no remote pass" '[ $RC = 0 ] && [[ $LOG == "route --stop-one claude3"* ]] && [[ $LOG != *ssh* ]] && ! grep -q hosts "$STATE_DIR/STOP-ONE/claude3.status"'
echo "---"; echo "passed $P, failed $F"
[ $F = 0 ]
