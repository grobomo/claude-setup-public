#!/bin/bash
# Test (#2620): the planner run is a clock user job; the old
# timer drafts are gone and the unit is marked retired.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ ! -e "$R/modules/clock/user-jobs.d/planner-run" ] && [ ! -e "$R/modules/clock/user-jobs.d/planner-run.json" ] && ok "old lane clean" || no "old lane still has job"
[ -x "$J/planner-run" ] && ok "job executable" || no "job missing"
bash -n "$J/planner-run" && ok "job syntax" || no "job syntax"
sed -n 2p "$J/planner-run" | grep -q '^# Clock user job (#' \
  && ok "line 2 header" || no "line 2 header"
if python3 -I - "$J/planner-run.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 1 and 0 < m["timeout"] <= 10, m
assert "at" not in m, m
PY
then ok "manifest every 1, timeout <= 10"; else no "manifest"; fi
! grep -qi "15 min" "$J/planner-run" && ! grep -qi "post window" "$J/planner-run" \
  && ok "no 15 min post window in comments" || no "15 min window named"
grep -qx 'planner-run clock 1728' "$C/retired-units.d/planner-run" \
  && ok "retired" || no "not in retired-units.d"
U=$R/modules/runner/units
[ ! -e "$U/planner-run.timer" ] && [ ! -e "$U/planner-run.service" ] \
  && ok "unit drafts gone" || no "unit drafts still there"
# run the job on a stub tree with a stub systemd-run
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/modules/clock/user-jobs-fast.d" "$T/modules/runner"
cp "$J/planner-run" "$T/modules/clock/user-jobs-fast.d/"
printf 'import sys\nopen("%s/argv","w").write(" ".join(sys.argv[1:]))\n' \
  "$T" > "$T/modules/runner/start-planner-run"
# fake systemd-run with the real rules (#2713)
cp "$R/tests/lib/fake-systemd-run" "$T/sdr"
chmod +x "$T/sdr"
printf '#!/bin/bash\nexit 3\n' > "$T/sctl-idle"
chmod +x "$T/sctl-idle"
HOME=$T/home STUB_ARGS=$T/args STUB_PATH=$T/upath SYSTEMD_RUN=$T/sdr \
  SYSTEMCTL=$T/sctl-idle \
  "$T/modules/clock/user-jobs-fast.d/planner-run" >/dev/null 2>&1
grep -q -- '--user' "$T/args" && grep -q -- '--no-block' "$T/args" \
  && grep -q -- '--unit=planner-run-run' "$T/args" \
  && grep -q -- 'RuntimeMaxSec=2100' "$T/args" \
  && ok "detached transient unit, 2100 s cap" || no "systemd-run options"
grep -q -- 'PLANNER_STUCK_CMD=.*list-customer-stuck-points --from .*/.config/claude-setup/customer-setup-issues.txt' "$T/args" \
  && ok "PLANNER_STUCK_CMD set to the --from list" || no "PLANNER_STUCK_CMD missing"
[ "$(cat "$T/argv" 2>/dev/null)" = "--p0 1728" ] \
  && ok "starter run with --p0 1728" || no "starter args"
[ -e "$T/home/.cache/planner-run.lock" ] && ok "lock used" || no "no lock"
grep -qx "$T/home/.local/bin:.*" "$T/upath" 2>/dev/null \
  && ok "unit PATH has ~/.local/bin" || no "unit PATH lacks ~/.local/bin"
# #3365: unit active -> skip, exit 0, no systemd-run call
printf '#!/bin/bash\nexit 0\n' > "$T/sctl-active"
chmod +x "$T/sctl-active"
rm -f "$T/args" "$T/argv"
out=$(HOME=$T/home STUB_ARGS=$T/args SYSTEMD_RUN=$T/sdr \
  SYSTEMCTL=$T/sctl-active \
  "$T/modules/clock/user-jobs-fast.d/planner-run" 2>&1); rc=$?
[ $rc = 0 ] && [ "$out" = "planner-run: skipped, still running" ] \
  && [ ! -e "$T/args" ] && [ ! -e "$T/argv" ] \
  && ok "active unit: skipped, exit 0, no unit" \
  || no "active unit not skipped ($rc: $out)"
# #3487: fake systemctl prints a state, logs calls
mk() { printf '#!/bin/bash\necho "$*" >>%s/calls\n[ "$2" = is-active ] && { echo %s; exit 3; }\nexit 0\n' "$T" "$1" > "$T/sctl-$1"; chmod +x "$T/sctl-$1"; }
mk activating; mk deactivating; mk failed; mk inactive
run() { rm -f "$T/args" "$T/argv" "$T/calls"
  out=$(HOME=$T/home STUB_ARGS=$T/args SYSTEMD_RUN=$T/sdr \
    SYSTEMCTL=$T/sctl-$1 \
    "$T/modules/clock/user-jobs-fast.d/planner-run" 2>&1); rc=$?; }
run activating
[ $rc = 0 ] && [ "$out" = "planner-run: skipped, still running" ] \
  && [ ! -e "$T/args" ] \
  && ok "activating: skipped, exit 0, no unit" \
  || no "activating not skipped ($rc: $out)"
run inactive
grep -q -- 'ExecStopPost=.*/log-detached-result planner-run' "$T/args" \
  && grep -q -- 'CLOCK_STATE_DIR=/' "$T/args" \
  && ok "ExecStopPost writes planner-run.last, state dir set" \
  || no "ExecStopPost/CLOCK_STATE_DIR missing: $(cat "$T/args")"
run deactivating
[ $rc = 0 ] && [ "$out" = "planner-run: skipped, still stopping" ] \
  && [ ! -e "$T/args" ] \
  && ok "deactivating: skipped, exit 0, no unit" \
  || no "deactivating not skipped ($rc: $out)"
run failed
grep -qx -- '--user reset-failed planner-run-run.service' "$T/calls" \
  && [ -e "$T/args" ] && [ "$(cat "$T/argv")" = "--p0 1728" ] \
  && ok "failed: reset-failed, then started" \
  || no "failed unit ($rc: $out)"
run inactive
! grep -q reset-failed "$T/calls" && [ -e "$T/args" ] \
  && ok "inactive: started, no reset" || no "inactive ($rc: $out)"
# #3877: retry once when the unit name is still loaded
L="Failed to start transient service unit: Unit planner-run-run.service was already loaded or has a fragment file."
mkr() { # $1 = fails before success (0,1,9), $2 = stderr line
  printf '#!/bin/bash\necho x >>%s/n\nn=$(wc -l <%s/n)\n[ "$n" -le %s ] && { echo "%s" >&2; exit 1; }\nexit 0\n' \
    "$T" "$T" "$1" "$2" > "$T/sdr-r"; chmod +x "$T/sdr-r"; }
rr() { rm -f "$T/n"
  out=$(HOME=$T/home PLANNER_RETRY_PAUSE=0 SYSTEMD_RUN=$T/sdr-r \
    SYSTEMCTL=$T/sctl-inactive \
    "$T/modules/clock/user-jobs-fast.d/planner-run" 2>&1); rc=$?
  calls=$(wc -l <"$T/n" 2>/dev/null || echo 0); }
mkr 1 "$L"; rr
[ $rc = 0 ] && [ "$calls" = 2 ] \
  && ok "loaded once: retried, exit 0" || no "retry ($rc, $calls: $out)"
mkr 9 "$L"; rr
[ $rc = 1 ] && [ "$calls" = 2 ] && [ "$(echo "$out" | wc -l)" = 1 ] \
  && echo "$out" | grep -q planner-run-run.service \
  && ok "loaded twice: exit 1, one line naming unit" || no "twice ($rc, $calls: $out)"
mkr 9 "Failed to start: Access denied"; rr
[ $rc = 1 ] && [ "$calls" = 1 ] \
  && ok "other error: no retry" || no "other error ($rc, $calls: $out)"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
