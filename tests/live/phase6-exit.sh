#!/bin/bash
# phase6-exit.sh (#1856, plan rebuild-phase-6 step 10): run exit checks X1 to X5,
# print one line each and a summary. Read only: never starts or stops a unit.
#   tests/live/phase6-exit.sh
# Line: "X<n> PASS|FAIL|SKIP detail". Exit 1 on any FAIL and print "add manager label".
# SKIP (X5 browser check exit 3) is not a failure. Env overrides, for the dry run:
#   P6_AUDIT P6_INVENTORY P6_NOLONG P6_SCENARIOS P6_BROWSER P6_SYSTEMCTL (commands)
#   P6_CHECK_TIMEOUT seconds per check (default 100; a hang is FAIL, X5 SKIP, #2251)
#   P6_SCENARIO_TIMEOUT seconds for X4, all scenarios (default 2700, as the daily
#     red-scenario-check; 100 s is far too short, #3246)
# A timeout is rc 124, or 137 when timeout -k had to send KILL (TERM was ignored).
#   P6_MAX_TIMERS (default 12), P6_TIMER_GREP (system timers to count, default claude)
set -u
R=$(cd "$(dirname "$0")/../.." && pwd)
audit=${P6_AUDIT:-$R/tools/audit-board-writers}
inv=${P6_INVENTORY:-$R/tools/inventory-timers}
nolong=${P6_NOLONG:-$R/tools/check-no-long-claude}
scen=${P6_SCENARIOS:-$R/tests/harness/run-all-scenarios}
browser=${P6_BROWSER:-$R/tools/check-comms-app-browser}
sysctl=${P6_SYSTEMCTL:-systemctl}
max=${P6_MAX_TIMERS:-12}
tgrep=${P6_TIMER_GREP:-claude}
fails=0
tmo=${P6_CHECK_TIMEOUT:-100}
stmo=${P6_SCENARIO_TIMEOUT:-2700}
lim() { timeout -k 3 "$tmo" "$@"; } # rc 124 (137 after KILL) = timed out; kills the group
first() { head -n 1 | cut -c1-120; }
report() { # name status detail
    echo "$1 $2 $3"
    [ "$2" = FAIL ] && fails=$((fails + 1))
}
# run NAME CMD...: PASS on exit 0, FAIL otherwise (the exit code is never dropped)
run() {
    local n=$1 out rc; shift
    out=$(lim "$@" 2>&1); rc=$?
    if [ $rc -eq 124 ] || [ $rc -eq 137 ]; then report "$n" FAIL "timeout after ${tmo}s"
    elif [ $rc -eq 0 ]; then report "$n" PASS "$(echo "$out" | first)"
    else report "$n" FAIL "exit $rc $(echo "$out" | first)"; fi
}

run X1 "$audit"

# X2: keep-marked timers, and timers systemd really has (user + matching system)
keep=$(lim "$inv" --count 2>&1); rc=$?
case $keep in '' | *[!0-9]*) rc=1 ;; esac
if [ $rc -ne 0 ]; then report X2 FAIL "inventory exit $rc $(echo "$keep" | first)"
else
    u=$(lim "$sysctl" --user list-timers --all --no-legend 2>&1); r1=$?
    if [ $r1 -ne 0 ] && [ -z "${XDG_RUNTIME_DIR:-}" ]; then # no user bus: retry (#2246)
        u=$(XDG_RUNTIME_DIR=/run/user/$(id -u) lim "$sysctl" --user list-timers --all --no-legend 2>&1); r1=$?
    fi
    s=$(lim "$sysctl" list-timers --all --no-legend 2>&1); r2=$?
    if [ $r1 -ne 0 ] && [ $r2 -eq 0 ]; then report X2 FAIL "no user bus: run from the manager session (user $r1)"
    elif [ $r1 -ne 0 ] || [ $r2 -ne 0 ]; then report X2 FAIL "systemctl failed (user $r1, system $r2)"
    else
        nu=$(echo "$u" | grep -c 'timer')
        ns=$(echo "$s" | grep -c "$tgrep")
        tot=$((nu + ns))
        if [ "$keep" -gt "$max" ] || [ "$tot" -gt "$max" ]; then
            report X2 FAIL "keep $keep, systemd $tot (user $nu, system $ns), max $max"
        else report X2 PASS "keep $keep, systemd $tot (user $nu, system $ns), max $max"; fi
    fi
fi

run X3 "$nolong"

out=$(timeout -k 3 "$stmo" "$scen" 2>&1); rc=$?
last=$(echo "$out" | tail -n 1 | cut -c1-120)
if [ $rc -eq 0 ]; then report X4 PASS "$last"
elif [ $rc -eq 124 ] || [ $rc -eq 137 ]; then report X4 FAIL "timeout after ${stmo}s"
else report X4 FAIL "exit $rc $last"; fi

out=$(lim "$browser" 2>&1); rc=$?
case $rc in
    124 | 137) report X5 SKIP "browser check timeout after ${tmo}s" ;;
    0) report X5 PASS "hub-status page" ;;
    3) report X5 SKIP "browser check skipped: $(echo "$out" | tail -n 1 | cut -c1-100)" ;;
    *) report X5 FAIL "exit $rc $(echo "$out" | grep FAIL | first)" ;;
esac

if [ $fails -gt 0 ]; then
    echo "phase6-exit: $fails of 5 checks FAILED"
    echo "add manager label"
    exit 1
fi
echo "phase6-exit: all checks passed (SKIP is not a failure)"
