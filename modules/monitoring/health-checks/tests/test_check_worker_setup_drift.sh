#!/bin/sh
# Tests for checks/check-worker-setup-drift.sh (#758): fake worker
# list, fake check and probe commands.
# Usage: sh modules/monitoring/health-checks/tests/test_check_worker_setup_drift.sh
set -eu
D=$(cd "$(dirname "$0")" && pwd)/..
S=${CHECK:-$D/checks/check-worker-setup-drift.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
cat > "$T/chk" <<'X'
#!/bin/sh
echo "$1 $2" >> "$CALLS"
echo "OK   bin/gh sha256"
[ "$2" = claude5 ] && echo "FAIL board repo"
[ "$2" = claude6 ] && { echo "FAIL git name"; echo "FAIL repo clone"; }
[ "$2" = claude7 ] && exit 2
exit 0
X
cat > "$T/probe" <<'X'
#!/bin/sh
echo "$1" >> "$PCALLS"
[ "$1" != down ]
X
chmod +x "$T/chk" "$T/probe"
export CHECK_CMD="$T/chk" PROBE_CMD="$T/probe" CALLS="$T/calls" PCALLS="$T/pcalls"
export ROUTE_ROSTER="$T/none"
fails=0
t() { # name want_rc want_exact_output
  set +e; out=$("$S" 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && [ "$out" = "$3" ]
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
w() { printf '%s\n' "$@" > "$T/list"; export WORKER_LIST="$T/list"; }
: > "$T/calls"
w "local claude2" "vps2 claude4"
t "1 all OK prints nothing" 0 ""
w "local claude2" "vps2 claude5"
t "2 one FAIL, named" 1 "claude5@vps2: FAIL board repo"
w "vps2 claude6"
t "3 two FAILs, two lines" 1 "claude6@vps2: FAIL git name
claude6@vps2: FAIL repo clone"
w "down claude5"; : > "$T/calls"
t "4 unreachable: one line" 1 "claude5@down: unreachable"
[ ! -s "$T/calls" ] && echo "ok   5 unreachable host: check not run" ||
  { echo "FAIL 5 check ran on unreachable host"; fails=$((fails+1)); }
w "local claude7"
t "6 exit non-zero, no FAIL line" 1 "claude7@local: check failed (exit 2)"
: > "$T/list"
t "7 empty list prints nothing" 0 ""
w "local claude2" "down claude5" "vps2 claude5"
t "8 mixed: only the bad host" 1 "claude5@down: unreachable
claude5@vps2: FAIL board repo"
# roster -> list (no WORKER_LIST): remote lines used, comments skipped
unset WORKER_LIST
# no real getent: a host with a local claude5 would add a line (#899)
export LOCAL_WORKERS_CMD=true
printf '# c\nvps2 claude5 2\nlocal claude2 1\nbad line\n' > "$T/roster"
ROUTE_ROSTER="$T/roster" t "9 roster line read" 1 "claude5@vps2: FAIL board repo"
# -ctl alias: probe and check get the login alias (strip -ctl)
: > "$T/pcalls"; : > "$T/calls"
printf 'vps2-ctl claude5 2\nvps3-ctl claude4 1 # login=vps3x\n' > "$T/roster"
ROUTE_ROSTER="$T/roster" t "10 -ctl roster host" 1 "claude5@vps2-ctl: FAIL board repo"
[ "$(sort "$T/pcalls" | tr '\n' ' ')" = "vps2 vps3x " ] &&
  [ "$(grep -v ^local "$T/calls" | sort | tr '\n' ' ')" = "vps2 claude5 vps3x claude4 " ] &&
  echo "ok   11 probe+check use login alias, override works" ||
  { echo "FAIL 11 aliases: $(cat "$T/pcalls" "$T/calls" | tr '\n' ' ')"; fails=$((fails+1)); }
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
