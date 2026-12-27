#!/bin/bash
# Tests for tools/reap-worker-orphans (#810): a fake /proc tree, a
# fake as-worker that "kills" by removing the fake /proc entry.
# Usage: bash tests/test_reap_worker_orphans.sh [TOOL]
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
TOOL=${1:-$D/tools/reap-worker-orphans}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
chk() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
UP=100000
# mkproc PID COMM UID PPID SID AGE_S ARGV...: one fake /proc entry
mkproc() {
  local d=$T/proc/$1 st=$(( (UP - $6) * $(getconf CLK_TCK) ))
  mkdir -p "$d"
  printf '%s (%s) S %s %s %s 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 %s 0 25600\n' \
    "$1" "$2" "$4" "$5" "$5" "$st" >"$d/stat"
  printf 'Name:\t%s\nUid:\t%s\t%s\t%s\t%s\n' "$2" "$3" "$3" "$3" "$3" >"$d/status"
  shift 6; printf '%s\0' "$@" >"$d/cmdline"
}
build() {
  rm -rf "$T/proc"; mkdir -p "$T/proc"; echo "$UP.00 1.00" >"$T/proc/uptime"
  mkproc 1 systemd 0 0 1 99999 /usr/lib/systemd/systemd
  mkproc 500 systemd 1000 1 500 99000 /usr/lib/systemd/systemd --user
  # the worker's own user manager and what runs under it: kept
  mkproc 600 systemd 2003 1 600 50000 /usr/lib/systemd/systemd --user
  mkproc 601 "(sd-pam)" 2003 600 600 50000 "(sd-pam)"
  mkproc 602 dbus-broker 2003 600 602 50000 /usr/bin/dbus-broker
  mkproc 603 catatonit 2003 600 603 50000 catatonit -P
  # a live route: leader (claude), sudo, claude -p, its Bash child
  mkproc 700 as-worker 1000 500 700 3000 bash /x/tools/as-worker claude3 route-810
  mkproc 701 sudo 0 700 700 3000 sudo -n -u claude3 -- claude -p
  mkproc 702 claude 2003 701 700 3000 claude -p
  mkproc 703 bash 2003 702 703 2500 bash -c sleep 9999
  # old orphan (parent: claude's systemd --user) + child + grandchild
  mkproc 800 bash 2003 500 800 1980 bash tools/shellcheck-all-shell-files
  mkproc 801 xargs 2003 800 800 1970 xargs shellcheck
  mkproc 802 shellcheck 2003 801 800 1960 shellcheck a.sh
  # young orphan: kept
  mkproc 900 sleep 2003 500 900 100 sleep 300
  # old orphan under pid 1 that ignores TERM: needs KILL
  mkproc 950 python3 2003 1 950 5000 python3 -c loop; : >"$T/proc/950/stubborn"
  # old, parent pid 1, but in the route's session: kept
  mkproc 960 node 2003 1 700 3000 node helper
  # podman pause process and a container monitor + container, both
  # under claude's systemd --user (real layout, 2026-12-16): kept
  mkproc 610 catatonit 2003 500 609 50000 catatonit -P
  mkproc 620 conmon 2003 500 620 5000 /usr/bin/conmon --api-version 1
  mkproc 621 sleep 2003 620 621 5000 sleep inf
  # rootless network helpers, same layout (#810 review): kept; 631 is
  # rootlessport-child as /proc shows it (comm cut at 15 chars)
  mkproc 630 pasta.avx2 2003 500 630 5000 /usr/bin/pasta.avx2 --config-net
  mkproc 631 rootlessport-ch 2003 500 631 5000 rootlessport-child
  # other accounts: not a listed worker, and root: kept
  mkproc 970 sleep 2004 500 970 5000 sleep 1
  mkproc 980 sshd 0 1 980 5000 sshd
}
cat >"$T/as-worker" <<EOF
#!/bin/bash
echo "\$*" >>"$T/aw.log"
sig=\$4; shift 5
for p in "\$@"; do
  [ "\$sig" = -TERM ] && [ -e "$T/proc/\$p/stubborn" ] && continue
  rm -rf "$T/proc/\$p"
done
EOF
chmod +x "$T/as-worker"
# fake board: prints $T/board.json (absent: fails); fake route-stop: logs its args
cat >"$T/board" <<EOF
#!/bin/bash
echo "ttl=\$BOARD_CARDS_TTL" >>"$T/board.log"
cat "$T/board.json" 2>/dev/null || exit 1
EOF
cat >"$T/route-stop" <<EOF
#!/bin/bash
echo "\$*" >>"$T/rs.log"
EOF
chmod +x "$T/board" "$T/route-stop"
export REAP_BOARD_CMD=$T/board REAP_ROUTE_STOP=$T/route-stop
export ROUTE_PROC=$T/proc ROUTE_WORKERS="claude3 claude9" REAP_WORKER_UIDS="claude3=2003" \
  AS_WORKER=$T/as-worker REAP_WAIT=1 ROUTE_HISTORY=$T/hist.jsonl
unset ORPHAN_MIN_AGE ROUTE_REMOTE
kept="1 500 600 601 602 603 610 620 621 630 631 700 701 702 703 900 960 970 980"
all_kept() { for p in $kept; do [ -d "$T/proc/$p" ] || return 1; done; }
never_signalled() { for p in $kept; do grep -qw -- "$p" "$T/aw.log" 2>/dev/null && return 1; done; return 0; }

build; rm -f "$T/aw.log" "$T/hist.jsonl"
out=$(python3 "$TOOL" --dry-run 2>&1); rc=$?
chk "1 dry-run: lists the 2 old orphans only, signals nothing, no history" \
  '[ $rc = 0 ] && [ "$(grep -c "^reap-worker-orphans: dry-run claude3" <<<"$out")" = 2 ] && grep -q "pid 800 age 1980s rss 300MB +2 child" <<<"$out" && grep -q "pid 950 " <<<"$out" && [ ! -e "$T/aw.log" ] && [ ! -e "$T/hist.jsonl" ] && all_kept && [ -d "$T/proc/800" ]'

build; rm -f "$T/aw.log" "$T/hist.jsonl"
out=$(python3 "$TOOL" 2>&1); rc=$?
chk "2 orphan + descendants get TERM as the worker" \
  'grep -qx "claude3 reap-orphans kill -TERM -- 800 801 802" "$T/aw.log" && [ ! -d "$T/proc/800" ] && [ ! -d "$T/proc/801" ] && [ ! -d "$T/proc/802" ] && grep -q "stopped claude3 pid 800" <<<"$out"'
chk "3 TERM ignored: KILL after the wait" \
  'grep -qx "claude3 reap-orphans kill -KILL -- 950" "$T/aw.log" && [ ! -d "$T/proc/950" ] && grep -q "killed claude3 pid 950" <<<"$out"'
chk "4 kept: young orphan, route session, own systemd --user and its children, podman, other users" \
  '[ $rc = 0 ] && all_kept && never_signalled'
chk "5 history: one orphan-reap row per orphan" \
  '[ "$(grep -c "\"kind\": \"orphan-reap\"" "$T/hist.jsonl")" = 2 ] && grep -q "\"pid\": 800, \"age_s\": 1980, \"rss_mb\": 300, \"children\": 2, \"result\": \"stopped\"" "$T/hist.jsonl"'

build; rm -f "$T/aw.log"
out=$(ORPHAN_MIN_AGE=50 python3 "$TOOL" --dry-run 2>&1)
chk "6 ORPHAN_MIN_AGE=50: the young orphan counts too" 'grep -q "pid 900 age 100s" <<<"$out"'
chk "6b ORPHAN_MIN_AGE=50: pasta and rootlessport-child still kept" \
  '! grep -qE "pid (630|631) " <<<"$out"'

build; rm -f "$T/aw.log"
out=$(ROUTE_REMOTE=1 ROUTE_ROSTER=$T/roster python3 "$TOOL" --dry-run 2>&1)
printf 'local claude9 1\nvps2 claude3 1\n' >"$T/roster"
out2=$(ROUTE_REMOTE=1 ROUTE_ROSTER=$T/roster python3 "$TOOL" --dry-run 2>&1)
chk "7 roster: only local workers (no file: ROUTE_WORKERS)" \
  'grep -q "pid 800" <<<"$out" && [ -z "$out2" ]'

out=$(python3 "$TOOL" --bogus 2>&1); rc=$?
chk "8 unknown option: usage, exit 2" '[ $rc = 2 ] && grep -q usage <<<"$out"'

rm -rf "$T/proc"; out=$(python3 "$TOOL" 2>&1); rc=$?
chk "9 no /proc: skipped, exit 0" '[ $rc = 0 ] && grep -q skipped <<<"$out"'

# no-card runs (#1669): leader 700 is claude3's route-810, 3000 s old
ST=$(( (UP - 3000) * $(getconf CLK_TCK) ))
nocard() { build; rm -f "$T/rs.log" "$T/hist.jsonl"; printf '%s' "$1" >"$T/board.json"; shift
  out=$(env "$@" python3 "$TOOL" 2>&1); }
nocard '[{"number":811,"status":"Now"},{"number":810,"status":"Verify"}]' X=1
chk "10 card not in Now: route-stop WORKER CARD PID START, one line, one history row" \
  'grep -qx "claude3 810 700 $ST" "$T/rs.log" && [ "$(wc -l <"$T/rs.log")" = 1 ] && grep -q "no-card-stop stopped claude3 card #810 pid 700" <<<"$out" && grep -q "\"kind\": \"nocard-stop\", .*\"card\": 810" "$T/hist.jsonl"'
nocard '[{"number":810,"status":"Now"}]' X=1
chk "11 card in Now: nothing stopped" '[ ! -e "$T/rs.log" ] && ! grep -q no-card <<<"$out"'
nocard '[]' X=1
chk "12 board lists no Now card (looks like a failed read): nothing stopped" '[ ! -e "$T/rs.log" ]'
nocard 'not json' X=1
chk "12b board output is not JSON: nothing stopped" '[ ! -e "$T/rs.log" ]'
build; rm -f "$T/rs.log" "$T/board.json"; out=$(python3 "$TOOL" 2>&1)
chk "12c board command fails: nothing stopped" '[ ! -e "$T/rs.log" ]'
nocard '[{"number":811,"status":"Now"}]' NOCARD_MIN_AGE=4000
chk "13 leader younger than NOCARD_MIN_AGE: kept" '[ ! -e "$T/rs.log" ]'
nocard '[{"number":811,"status":"Now"}]' ROUTE_WORKERS=claude9
chk "14 leader of a worker not in the local list: kept" '[ ! -e "$T/rs.log" ]'
build; rm -f "$T/rs.log" "$T/hist.jsonl"; echo '[{"number":811,"status":"Now"}]' >"$T/board.json"
out=$(python3 "$TOOL" --dry-run 2>&1)
chk "15 dry-run: prints no-card-stop dry-run, stops nothing, no history" \
  '[ ! -e "$T/rs.log" ] && grep -q "no-card-stop dry-run claude3 card #810" <<<"$out" && [ ! -e "$T/hist.jsonl" ]'
rm -f "$T/board.json"

# lazy board read (#3572)
unset BOARD_CARDS_TTL
rm -f "$T/board.log"
nocard '[{"number":811,"status":"Now"}]' NOCARD_MIN_AGE=4000
chk "16 only a young leader: board not called" '[ ! -e "$T/board.log" ] && [ ! -e "$T/rs.log" ]'
rm -f "$T/board.log"
nocard '[{"number":811,"status":"Now"}]' ROUTE_WORKERS=claude9
chk "17 no leader: board not called" '[ ! -e "$T/board.log" ]'
rm -f "$T/board.log"
nocard '[{"number":811,"status":"Now"}]' X=1
chk "18 old leader not in Now: board once, route-stop once, TTL 120" \
  '[ "$(cat "$T/board.log")" = "ttl=120" ] && [ "$(wc -l <"$T/rs.log")" = 1 ]'
rm -f "$T/board.log"
nocard '[{"number":811,"status":"Now"}]' BOARD_CARDS_TTL=45
chk "19 BOARD_CARDS_TTL=45 set: board sees 45" '[ "$(cat "$T/board.log")" = "ttl=45" ]'
rm -f "$T/board.json" "$T/board.log"

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
