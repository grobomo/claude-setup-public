#!/bin/bash
# #1861: the folded cleanups unit: one lock, OnFailure=, each job
# keeps its cadence, a failing job does not stop the rest.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
t "service has one flock" '[ "$(grep -c "^ExecStart=/usr/bin/flock -n " "$D/cleanups.service")" = 1 ]'
t "service has OnFailure=" 'grep -q "^OnFailure=cleanups-failed.service" "$D/cleanups.service"'
t "timer is minutely" 'grep -q "^OnCalendar=minutely" "$D/cleanups.timer"'
t "all 7 jobs listed (gh-limit-alert #1948)" 'for j in gh-limit-alert check-disk-usage clean-claude-scratch prune-podman-images snapshot-disk-fill archive-done-cards log-memory-hogs; do grep -q "^$j " "$D/run-cleanups.sh" || exit 1; done'
# #1874: the REAL default job list, every timeout must be valid for GNU timeout
# (s, m, h, d). "3min" is systemd syntax and made every job fail.
real=$(awk '/^  cat <<JOBS/{f=1;next} /^JOBS/{f=0} f' "$D/run-cleanups.sh")
t "real list has 7 jobs" '[ "$(printf "%s\n" "$real" | wc -l)" = 7 ]'
t "real list: every timeout is valid for timeout(1)" 'printf "%s\n" "$real" | while read -r n p tmo c; do timeout "$tmo" true 2>/dev/null || { echo "bad $n $tmo"; exit 1; }; done'
t "timeout rejects 3min (the guard is real)" '! timeout 3min true 2>/dev/null'
cat >"$T/jobs" <<J
a 60 5s touch $T/a.ran
b 60 5s false
c 3600 5s touch $T/c.ran
J
run() { CLEANUPS_STATE=$T/s CLEANUPS_JOBS=$T/jobs bash "$D/run-cleanups.sh" 2>/dev/null; }
run; rc=$?; export rc
t "failing job gives exit 1" '[ $rc = 1 ]'
t "job after the failure still ran" '[ -f "$T/c.ran" ]'
t "failed list names b only" '[ "$(cat $T/s/failed)" = b ]'
rm -f "$T/a.ran" "$T/c.ran"
run
t "second run at once: nothing due" '[ ! -f "$T/a.ran" ] && [ ! -f "$T/c.ran" ]'
echo 1 >"$T/s/a.stamp"; echo 1 >"$T/s/c.stamp"
run
t "old stamps: both due again" '[ -f "$T/a.ran" ] && [ -f "$T/c.ran" ]'
exit $fail
