#!/bin/bash
# Test (#2586): the CI jobs run as a clock user job; the old
# timer is retired. The unit files stay while the installer
# (set -eu) still copies them.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/ci-health" ] && ok "job executable" || no "job missing or not executable"
bash -n "$J/ci-health" && ok "job syntax" || no "job syntax"
sed -n 2p "$J/ci-health" | grep -q '^# Clock user job (#' \
  && ok "line 2 header" || no "line 2 header"
grep -q 'flock -n' "$J/ci-health" && grep -q -- '--no-block' "$J/ci-health" && grep -q 'run-ci-health.sh' "$J/ci-health" \
  && ok "job starts run-ci-health.sh detached under flock" || no "job lacks flock or runner"
if python3 -I - "$J/ci-health.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 1 and m["timeout"] > 0 and "at" not in m, m
PY
then ok "manifest every 1"; else no "manifest missing or wrong"; fi
grep -qx 'ci-health clock 1728' "$C/retired-units.d/ci-health" \
  && ok "retired" || no "not in retired-units.d"
# the job runs the runner in role-agents with the lock (stub tree)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/modules/clock/user-jobs.d" \
  "$T/modules/claude/role-agents" "$T/modules/claude/continuous-work"
cp "$J/ci-health" "$T/modules/clock/user-jobs.d/"
printf '#!/bin/bash\npwd > "%s/cwd"\n' "$T" > "$T/modules/claude/continuous-work/run-ci-health.sh"
# stub systemd-run: take the options, run the command in the dir
# fake systemd-run with the real rules (#2713)
cp "$R/tests/lib/fake-systemd-run" "$T/sdr"
chmod +x "$T/sdr"
HOME=$T/home STUB_ARGS=$T/args STUB_PATH=$T/upath SYSTEMD_RUN=$T/sdr \
  "$T/modules/clock/user-jobs.d/ci-health" >/dev/null 2>&1
grep -q -- '--user' "$T/args" && grep -q -- '--unit=ci-health-run' "$T/args" \
  && ok "transient user unit" || no "systemd-run options"
[ "$(cat "$T/cwd" 2>/dev/null)" = "$T/modules/claude/role-agents" ] \
  && ok "job runs runner in role-agents" || no "runner not run there"
[ -e "$T/home/.cache/ci-health-run.lock" ] && ok "lock file used" || no "no lock file"
grep -qx "$T/home/.local/bin:.*" "$T/upath" 2>/dev/null \
  && ok "unit PATH has ~/.local/bin" || no "unit PATH lacks ~/.local/bin"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
