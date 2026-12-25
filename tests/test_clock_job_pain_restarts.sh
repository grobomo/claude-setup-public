#!/bin/bash
# Test (#3089): pain-restarts clock job launcher and --pass steps.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/pain-restarts" ] && bash -n "$J/pain-restarts" && ok "job executable, syntax" || no "job"
if python3 -I - "$J/pain-restarts.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m == {"every": 1, "timeout": 10}, m
PY
then ok "manifest"; else no "manifest"; fi
CLOCK_JOBS_DIR=$J python3 -I "$R/modules/clock/jobs.py" --list-jobs | grep -q '^pain-restarts' \
  && ok "listed by jobs.py" || no "not listed"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/modules/clock/user-jobs-fast.d" "$T/modules/pain" "$T/tools"
cp "$J/pain-restarts" "$T/modules/clock/user-jobs-fast.d/"
# stub steps log their name; STUB_FAIL names one that fails
for s in modules/pain/apply_restarts.py tools/fill-pain-inputs tools/run-pain-detectors tools/write-pain-readings; do
  printf '#!/bin/bash\necho %s >> "%s/steps"\n[ "${STUB_FAIL:-}" = %s ] && exit 3\nexit 0\n' "$(basename $s)" "$T" "$(basename $s)" > "$T/$s"
done
printf '#!/bin/bash\n[ -e "%s/active" ]\n' "$T" > "$T/systemctl"
printf '#!/bin/bash\necho "$*" >> "%s/starts"; touch "%s/active"\n' "$T" "$T" > "$T/systemd-run"
chmod +x "$T/systemctl" "$T/systemd-run"
K=$T/modules/clock/user-jobs-fast.d/pain-restarts
L="env SYSTEMCTL=$T/systemctl SYSTEMD_RUN=$T/systemd-run"
if $L "$K" && [ "$(wc -l < "$T/starts")" = 1 ] && grep -q -- '--unit=pain-restarts-pass' "$T/starts" \
  && grep -q -- 'RuntimeMaxSec=280' "$T/starts" && grep -q -- '--pass' "$T/starts"; then
  ok "inactive: one launch with --pass"; else no "first launch"; fi
o=$($L "$K"); rc=$?
if [ $rc = 0 ] && echo "$o" | grep -q 'skipped, still running' && [ "$(wc -l < "$T/starts")" = 1 ]; then
  ok "active: skip line, no launch"; else no "active skip (rc=$rc o=$o)"; fi
# --pass: stubs are run through python3 -I too, so give python-style steps a bash shebang run
# via a shim: replace /usr/bin/python3 use by testing only the order and failure handling.
sed -i 's|/usr/bin/python3 -I|/bin/bash|' "$K"
rm -f "$T/steps"
"$K" --pass 2>"$T/err"; rc=$?
[ $rc = 0 ] && [ "$(tr '\n' ' ' < "$T/steps")" = "apply_restarts.py fill-pain-inputs run-pain-detectors write-pain-readings " ] \
  && ok "--pass runs the 4 steps in order, exit 0" || no "--pass order (rc=$rc)"
rm -f "$T/steps"
STUB_FAIL=fill-pain-inputs "$K" --pass 2>"$T/err"; rc=$?
if [ $rc != 0 ] && [ "$(wc -l < "$T/steps")" = 4 ] && [ "$(wc -l < "$T/err")" = 1 ] \
  && grep -q 'fill-pain-inputs' "$T/err"; then
  ok "failing step: later steps run, one stderr line, non-zero exit"; else no "failing step (rc=$rc)"; fi
[ "$fail" = 0 ]
