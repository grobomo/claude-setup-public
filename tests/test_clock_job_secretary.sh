#!/bin/bash
# Test (#2580): secretary runs as a clock user job
# and its old timer is retired.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/secretary" ] && ok "job executable" || no "job not executable"
bash -n "$J/secretary" && ok "job syntax" || no "job syntax"
grep -q 'continuous-work/run-secretary.sh' "$J/secretary" \
  && ok "job runs wrapper" || no "job does not run wrapper"
[ -r "$C/run-secretary.sh" ] && ok "wrapper exists" || no "wrapper missing"
if python3 -I - "$J/secretary.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 2, m
assert m["timeout"] == 10, m  # launcher (#3077)
assert "at" not in m, m
PY
then ok "manifest every=2 (1-min lane, #2596), timeout 10 (launcher, #3077)"; else no "manifest wrong"; fi
grep -qx 'secretary clock.timer 1728' "$C/retired-units.d/secretary" \
  && ok "old timer retired" || no "retired-units.d/secretary line missing"
CLOCK_JOBS_DIR=$J python3 -I "$R/modules/clock/jobs.py" --list-jobs \
  | grep -q '^secretary' && ok "listed by jobs.py" || no "not listed"
out=$(FOLD_ROOT=$R "$R/tools/report-fold-progress" | grep '^secretary')
case $out in *done*) ok "fold report: done";; *) no "fold report: $out";; esac
# Launcher (#3077): stubs for systemctl / systemd-run, wrapper stub in a temp copy.
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/modules/clock/user-jobs-fast.d" "$T/modules/claude/continuous-work"
cp "$J/secretary" "$T/modules/clock/user-jobs-fast.d/"
printf '#!/bin/sh\necho ran > "%s/ran"\n' "$T" > "$T/modules/claude/continuous-work/run-secretary.sh"
printf '#!/bin/bash\n[ -e "%s/active" ]\n' "$T" > "$T/systemctl"
printf '#!/bin/bash\necho "$*" >> "%s/starts"; touch "%s/active"\n' "$T" "$T" > "$T/systemd-run"
chmod +x "$T/systemctl" "$T/systemd-run"
K=$T/modules/clock/user-jobs-fast.d/secretary
L="env SYSTEMCTL=$T/systemctl SYSTEMD_RUN=$T/systemd-run"
if $L "$K" && [ "$(wc -l < "$T/starts")" = 1 ] && grep -q -- '--unit=secretary-pass' "$T/starts" \
  && grep -q -- '--pass' "$T/starts"; then ok "first launch starts one unit with --pass"; else no "first launch"; fi
[ ! -e "$T/ran" ] && ok "launcher did not run the pass itself" || no "launcher ran the pass"
o=$($L "$K"); rc=$?
if [ $rc = 0 ] && echo "$o" | grep -q 'skipped, still running' && [ "$(wc -l < "$T/starts")" = 1 ]; then
  ok "pass unit active: 'skipped, still running', exit 0, no second unit"; else no "active skip (rc=$rc o=$o)"; fi
grep -q -- '--setenv=SECRETARY_MAX_SEC=110' "$T/starts" && ok "launcher passes SECRETARY_MAX_SEC to the pass (#3440)" || no "SECRETARY_MAX_SEC not passed"
"$K" --pass && [ -e "$T/ran" ] && ok "--pass runs the wrapper" || no "--pass"
[ "$fail" = 0 ]
