#!/bin/bash
# Tests for the clock unit drafts (#1768, plan rebuild-phase-2 step 2):
#  1. systemd-analyze verify passes on the three units
#  2. the timer spelling: OnCalendar=*:0/15 gives 4 slots an hour; Persistent and AccuracySec are set
#  3. throwaway user timer: a failing oneshot built from the shipped clock.service
#     (its OnFailure= line kept) starts the failed unit, which writes a marker.
#     Closes the section 16 check "start limits and OnFailure= for oneshot timers".
# Exit 0 pass, 77 skip (no systemd-analyze, or no user manager for part 3), 1 fail.
cd "$(dirname "$0")/../.." || exit 1
U=modules/clock
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

command -v systemd-analyze >/dev/null || { echo "skip: no systemd-analyze"; exit 77; }
if out=$(systemd-analyze verify $U/clock.service $U/clock.timer $U/clock-failed.service 2>&1); then
    echo "ok: systemd-analyze verify"
else
    fail "verify: $out"
fi
grep -q '^OnFailure=clock-failed.service' $U/clock.service || fail "clock.service lacks OnFailure=clock-failed.service"
grep -q '^Type=oneshot' $U/clock.service || fail "clock.service is not oneshot"
grep -q '^Persistent=true' $U/clock.timer || fail "clock.timer lacks Persistent=true"
grep -q '^AccuracySec=1s' $U/clock.timer || fail "clock.timer lacks AccuracySec=1s"
grep -q '^OnCalendar=\*:0/15$' $U/clock.timer || fail "clock.timer lacks OnCalendar=*:0/15"
mins=$(systemd-analyze calendar --iterations=4 '*:0/15' 2>&1 | grep -Eo '[0-9]{2}:[0-9]{2}:00' | cut -d: -f2 | sort -u | tr '\n' ' ')
[ "$mins" = "00 15 30 45 " ] || fail "slots are '$mins', wanted 00 15 30 45"
echo "ok: timer spelling (slots: $mins)"

# part 3: real user manager
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
[ -S "$XDG_RUNTIME_DIR/bus" ] && export DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}
if ! systemctl --user is-system-running >/dev/null 2>&1; then
    echo "skip: no user systemd manager (parts 1 and 2 done, fails=$fails)"
    [ $fails = 0 ] && exit 77 || exit 1
fi
n=clock-throwaway-$$
ud=$XDG_RUNTIME_DIR/systemd/user   # in the manager's search path whatever HOME is (run-local-tests fakes HOME)
tmpd=$(mktemp -d)
mark=$tmpd/failed.marks
mkdir -p "$ud"
cleanup() {
    systemctl --user stop "$n.timer" "$n.service" "$n-failed.service" 2>/dev/null
    systemctl --user reset-failed "$n.service" 2>/dev/null
    rm -f "$ud/$n.service" "$ud/$n.timer" "$ud/$n-failed.service"
    systemctl --user daemon-reload
    rm -rf "$tmpd"
}
trap cleanup EXIT
# the shipped service: keep [Unit] OnFailure= (renamed), swap the command for /bin/false, drop the root-only sandbox
sed -e "s/^OnFailure=clock-failed.service/OnFailure=$n-failed.service/" \
    -e 's|^ExecStart=.*|ExecStart=/bin/false|' \
    -e '/^Environment=/d;/^ProtectSystem=/d;/^ReadWritePaths=/d;/^PrivateTmp=/d;/^NoNewPrivileges=/d' \
    $U/clock.service > "$ud/$n.service"
printf '[Service]\nType=oneshot\nExecStart=/bin/sh -c "echo fired >> %s"\n' "$mark" > "$ud/$n-failed.service"
# fires 3 times, 2 s apart (far denser than the real 15 min)
printf '[Timer]\nOnActiveSec=1\nOnUnitActiveSec=2\nAccuracySec=100ms\n' > "$ud/$n.timer"
systemctl --user daemon-reload
systemctl --user start "$n.timer"
for _ in $(seq 1 100); do
    [ -f "$mark" ] && [ "$(wc -l < "$mark")" -ge 2 ] && break
    sleep 0.2
done
runs=$(systemctl --user show "$n.service" -p NRestarts -p Result -p ActiveState 2>&1 | tr '\n' ' ')
systemctl --user stop "$n.timer"
sleep 0.5
fired=$(wc -l < "$mark" 2>/dev/null || echo 0)
if [ "$fired" -ge 2 ]; then
    echo "ok: OnFailure unit fired $fired times from the throwaway timer ($runs)"
else
    fail "OnFailure unit fired $fired times ($runs)"
fi
[ $fails = 0 ] && echo "ok: clock unit tests" || echo "FAIL: $fails"
exit $((fails > 0))
