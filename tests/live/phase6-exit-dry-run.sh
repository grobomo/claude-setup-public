#!/bin/bash
# phase6-exit-dry-run.sh (#1856): tests tests/live/phase6-exit.sh against fixture
# commands. Touches no host. Cases: 1 all pass, 2 each of X1..X5 failing alone
# (must exit 1, name that check, print "add manager label"), 3 X5 skip is not red,
# 4 systemctl failing, 5 timer count over the limit, 6 no user bus: retry with
# XDG_RUNTIME_DIR finds it (count), 7 still no bus (FAIL with the reason, #2246).
R=$(cd "$(dirname "$0")/../.." && pwd)
S=${P6_SCRIPT:-$R/tests/live/phase6-exit.sh}
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }
mk() { printf '#!/bin/bash\n%s\n' "$2" > "$W/$1"; chmod +x "$W/$1"; }
mk ok 'echo fine; exit 0'
mk bad 'echo broken; exit 1'
mk skip 'echo no memory; exit 3'
mk count 'echo 8'
mk sysok 'echo "timer-a.timer"; echo "claude-x.timer"'
mk sysbad 'exit 1'
# shellcheck disable=SC2016
mk sysxdg 'case " $* " in *" --user "*) [ -n "${XDG_RUNTIME_DIR:-}" ] || exit 1;; esac; echo "claude-x.timer"'
mk sysnobus 'case " $* " in *" --user "*) exit 1;; esac; echo "claude-x.timer"'
env_ok() { unset P6_MAX_TIMERS; export P6_AUDIT=$W/ok P6_INVENTORY=$W/count P6_NOLONG=$W/ok P6_SCENARIOS=$W/ok \
    P6_BROWSER=$W/ok P6_SYSTEMCTL=$W/sysok; }
go() { out=$(bash "$S" 2>&1); rc=$?; }

env_ok; go
[ $rc -eq 0 ] || bad "clean run exit $rc: $out"
[ "$(echo "$out" | grep -c ' PASS ')" -eq 5 ] || bad "clean run: want 5 PASS lines: $out"
echo "$out" | grep -q 'add manager label' && bad "clean run printed the label line"

for v in AUDIT:X1 NOLONG:X3 SCENARIOS:X4 BROWSER:X5 INVENTORY:X2 SYSTEMCTL:X2; do
    env_ok; export "P6_${v%%:*}=$W/bad"; [ "${v%%:*}" = SYSTEMCTL ] && export P6_SYSTEMCTL=$W/sysbad
    go; n=${v##*:}
    [ $rc -eq 1 ] || bad "$n failing: exit $rc, want 1"
    echo "$out" | grep -q "^$n FAIL" || bad "$n failing: not named: $out"
    echo "$out" | grep -q '^add manager label$' || bad "$n failing: no label line"
done

env_ok; export P6_BROWSER=$W/skip; go
[ $rc -eq 0 ] || bad "skip run exit $rc"
echo "$out" | grep -q '^X5 SKIP' || bad "skip line missing: $out"

env_ok; export P6_MAX_TIMERS=7; go
[ $rc -eq 1 ] || bad "over limit: exit $rc"
echo "$out" | grep -q '^X2 FAIL' || bad "over limit not failed: $out"

env_ok; export P6_SYSTEMCTL=$W/sysxdg; unset XDG_RUNTIME_DIR; go
[ $rc -eq 0 ] || bad "bus after retry: exit $rc: $out"
echo "$out" | grep -q '^X2 PASS keep 8, systemd 2' || bad "bus after retry: no count: $out"

env_ok; export P6_SYSTEMCTL=$W/sysnobus; unset XDG_RUNTIME_DIR; go
[ $rc -eq 1 ] || bad "no bus: exit $rc"
echo "$out" | grep -q '^X2 FAIL no user bus: run from the manager session' || bad "no bus: reason missing: $out"

[ $fails -eq 0 ] && echo "phase6-exit-dry-run: ok" && exit 0
exit 1
