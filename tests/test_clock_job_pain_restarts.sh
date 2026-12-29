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
  printf '#!/bin/bash\necho %s >> "%s/steps"\npwd >> "%s/cwds"\necho "$PAIN_DATA_DIR" >> "%s/dd"\necho "${PAIN_BOARD_CACHE:-unset}" >> "%s/bc"\n[ "${STUB_FAIL:-}" = %s ] && exit 3\nexit 0\n' "$(basename $s)" "$T" "$T" "$T" "$T" "$(basename $s)" > "$T/$s"
done
printf '#!/bin/bash\n[ -e "%s/active" ]\n' "$T" > "$T/systemctl"
printf '#!/bin/bash\necho "$*" >> "%s/starts"; touch "%s/active"\n' "$T" "$T" > "$T/systemd-run"
sed -i "s|^exit 0|echo \"\${PAIN_DETECT_LIVE_LIST:-unset}\" >> $T/ll\nexit 0|" "$T/tools/run-pain-detectors"
chmod +x "$T/systemctl" "$T/systemd-run"
K=$T/modules/clock/user-jobs-fast.d/pain-restarts
L="env SYSTEMCTL=$T/systemctl SYSTEMD_RUN=$T/systemd-run"
if $L "$K" && [ "$(wc -l < "$T/starts")" = 1 ] && grep -q -- '--unit=pain-restarts-pass' "$T/starts" \
  && grep -q -- 'RuntimeMaxSec=280' "$T/starts" && grep -q -- '--pass' "$T/starts"; then
  ok "inactive: one launch with --pass"; else no "first launch"; fi
o=$($L "$K"); rc=$?
if [ $rc = 0 ] && echo "$o" | grep -q 'skipped, still running' && [ "$(wc -l < "$T/starts")" = 1 ]; then
  ok "active: skip line, no launch"; else no "active skip (rc=$rc o=$o)"; fi
# --pass: /usr/bin/python3 becomes a shim that logs its argv, then runs the stub with bash.
printf '#!/bin/bash\necho "py $*" >> "%s/argv"\nshift\nexec /bin/bash "$@"\n' "$T" > "$T/py"
chmod +x "$T/py"
sed -i "s|/usr/bin/python3|$T/py|" "$K"
rm -f "$T/steps"
"$K" --pass 2>"$T/err"; rc=$?
[ $rc = 0 ] && [ "$(tr '\n' ' ' < "$T/steps")" = "apply_restarts.py fill-pain-inputs run-pain-detectors write-pain-readings " ] \
  && ok "--pass runs the 4 steps in order, exit 0" || no "--pass order (rc=$rc)"
grep -qx 'idle-with-work' "$T/ll" && ok "--pass hands PAIN_DETECT_LIVE_LIST=idle-with-work" || no "live list"
rm -f "$T/steps"
STUB_FAIL=fill-pain-inputs "$K" --pass 2>"$T/err"; rc=$?
if [ $rc != 0 ] && [ "$(wc -l < "$T/steps")" = 4 ] && [ "$(wc -l < "$T/err")" = 1 ] \
  && grep -q 'fill-pain-inputs' "$T/err"; then
  ok "failing step: later steps run, one stderr line, non-zero exit"; else no "failing step (rc=$rc)"; fi
# #3432: last line of combined output names the failed steps; none when all pass
o=$(STUB_FAIL=fill-pain-inputs "$K" --pass 2>&1); rc=$?
[ $rc = 1 ] && [ "$(echo "$o" | tail -n 1)" = "pain-restarts: failed steps: fill-pain-inputs" ] \
  && ok "failed pass: summary is the last line, exit 1" || no "summary line (rc=$rc o=$o)"
o=$("$K" --pass 2>&1); rc=$?
[ $rc = 0 ] && ! echo "$o" | grep -q 'failed steps' && ok "clean pass: no summary line" || no "clean pass (rc=$rc)"
# #3511: failed pass leaves pain-restarts.why, clean pass removes it
S=$T/state; mkdir -p "$S"; cp "$T/tools/fill-pain-inputs" "$T/fill.ok"
printf '#!/bin/bash\nexit 1\n' > "$T/tools/fill-pain-inputs"
CLOCK_STATE_DIR=$S "$K" --pass >/dev/null 2>&1
[ "$(cat "$S/pain-restarts.why" 2>/dev/null)" = "pain-restarts: failed steps: fill-pain-inputs" ] \
  && ok "failed pass leaves .why with the summary" || no ".why after fail"
cp "$T/fill.ok" "$T/tools/fill-pain-inputs"
CLOCK_STATE_DIR=$S "$K" --pass >/dev/null 2>&1
[ ! -e "$S/pain-restarts.why" ] && ok "clean pass leaves no .why" || no "stale .why"
# #3460: FAIL lines of fill-pain-inputs show and are named on the last line
cp "$T/tools/fill-pain-inputs" "$T/fill.keep"
printf '#!/bin/bash\necho "FAIL a-in: producer failed (exit 1): boom"\necho "FAIL b-in: producer failed (exit 124): no stderr"\nexit 1\n' > "$T/tools/fill-pain-inputs"
o=$("$K" --pass 2>&1); rc=$?; last=$(echo "$o" | tail -n 1)
if [ $rc = 1 ] && echo "$o" | grep -qx 'FAIL a-in: producer failed (exit 1): boom' \
  && echo "$o" | grep -qx 'FAIL b-in: producer failed (exit 124): no stderr' \
  && [[ $last = "pain-restarts: failed steps: fill-pain-inputs"* ]] \
  && [[ $last = *a-in* && $last = *b-in* && $last = *boom* ]] && [ ${#last} -le 300 ]; then
  ok "fill FAIL lines shown and named on the last line"; else no "fill FAIL names (rc=$rc o=$o)"; fi
printf '#!/bin/bash\necho "FAIL x-in: %0400d"\nexit 1\n' 0 > "$T/tools/fill-pain-inputs"
last=$("$K" --pass 2>&1 | tail -n 1)
[ ${#last} -le 300 ] && ok "long FAIL text: last line cut to 300" || no "long last line ${#last}"
cp "$T/fill.keep" "$T/tools/fill-pain-inputs"
# #3488: skip / timed out lines of run-pain-detectors show and are named
cp "$T/tools/run-pain-detectors" "$T/det.keep"
printf '#!/bin/bash\necho "run-pain-detectors: skip state-mismatch: state-mismatch-board missing" >&2\necho "run-pain-detectors: bad-post timed out after 10s" >&2\nexit 1\n' > "$T/tools/run-pain-detectors"
o=$("$K" --pass 2>&1); rc=$?; last=$(echo "$o" | tail -n 1)
if [ $rc = 1 ] && echo "$o" | grep -qx 'run-pain-detectors: skip state-mismatch: state-mismatch-board missing' \
  && echo "$o" | grep -qx 'run-pain-detectors: bad-post timed out after 10s' \
  && [[ $last = "pain-restarts: failed steps: run-pain-detectors ("* ]] \
  && [[ $last = *state-mismatch* && $last = *bad-post* ]] && [ ${#last} -le 300 ]; then
  ok "detector skip/timeout lines shown and named on the last line"; else no "detector names (rc=$rc o=$o)"; fi
printf '#!/bin/bash\necho "something else" >&2\nexit 1\n' > "$T/tools/run-pain-detectors"
last=$("$K" --pass 2>&1 | tail -n 1)
[ "$last" = "pain-restarts: failed steps: run-pain-detectors" ] \
  && ok "detector fail, no names: plain summary" || no "detector plain ($last)"
cp "$T/det.keep" "$T/tools/run-pain-detectors"
# #3841: write-pain-readings failed sensors are named on the last line
cp "$T/tools/write-pain-readings" "$T/wpr.keep"
printf '#!/bin/bash\necho "write-pain-readings: data-wiped: ValueError: x" >&2\nexit 1\n' > "$T/tools/write-pain-readings"
o=$("$K" --pass 2>&1); rc=$?; last=$(echo "$o" | tail -n 1)
if [ $rc = 1 ] && echo "$o" | grep -qx 'write-pain-readings: data-wiped: ValueError: x' \
  && [[ $last = *"write-pain-readings (data-wiped: ValueError: x)"* ]]; then
  ok "write-pain-readings failed sensor named on the last line"; else no "wpr names (rc=$rc o=$o)"; fi
cp "$T/wpr.keep" "$T/tools/write-pain-readings"
# #3848: failed write-pain-readings sensors are named with their error
cp "$T/tools/write-pain-readings" "$T/wpr.keep"
printf '#!/bin/bash\necho "write-pain-readings: worker-pr-stale: ValueError: stale input" >&2\nexit 1\n' > "$T/tools/write-pain-readings"
o=$("$K" --pass 2>&1); rc=$?
[ $rc = 1 ] && echo "$o" | grep -qx 'write-pain-readings: worker-pr-stale: ValueError: stale input' \
  && [ "$(echo "$o" | tail -n 1)" = "pain-restarts: failed steps: write-pain-readings (worker-pr-stale: ValueError: stale input)" ] \
  && ok "write-pain-readings sensor named with its error, stderr kept" || no "wpr name (rc=$rc o=$o)"
printf '#!/bin/bash\necho "write-pain-readings: a-sensor: KeyError: x" >&2\necho "write-pain-readings: b-sensor: OSError: y" >&2\nexit 1\n' > "$T/tools/write-pain-readings"
last=$("$K" --pass 2>&1 | tail -n 1)
[[ $last = *"(a-sensor: KeyError: x; b-sensor: OSError: y)" ]] && [ ${#last} -le 300 ] \
  && ok "two failed sensors both named" || no "wpr two ($last)"
printf '#!/bin/bash\necho "write-pain-readings: s: %0400d" >&2\nexit 1\n' 0 > "$T/tools/write-pain-readings"
last=$("$K" --pass 2>&1 | tail -n 1)
[ ${#last} -le 300 ] && ok "long sensor error: last line cut to 300" || no "wpr long ${#last}"
# #3952: a crash with none of its own lines: last stderr line is named
printf '#!/bin/bash\necho "Traceback (most recent call last):" >&2\necho "  File x" >&2\necho "ImportError: x" >&2\necho >&2\nexit 1\n' > "$T/tools/write-pain-readings"
last=$("$K" --pass 2>&1 | tail -n 1)
[ "$last" = "pain-restarts: failed steps: write-pain-readings (ImportError: x)" ] \
  && ok "traceback end named when no own lines" || no "wpr traceback ($last)"
cp "$T/wpr.keep" "$T/tools/write-pain-readings"
grep -q "^py -I $T/tools/run-pain-detectors\$" "$T/argv" \
  && ok "run-pain-detectors started by python3 -I" || no "run-pain-detectors argv"
rm -f "$T/cwds" "$T/dd"
(cd / && env -u PAIN_DATA_DIR XDG_STATE_HOME=/x/st "$K" --pass 2>/dev/null)
[ "$(sort -u "$T/cwds")" = "$(cd "$T" && pwd)" ] && [ "$(wc -l < "$T/cwds")" = 4 ] \
  && ok "every step runs in the repo root" || no "cwd: $(sort -u "$T/cwds" | tr '\n' ' ')"
[ "$(sort -u "$T/dd")" = /x/st/claude-setup ] && ok "PAIN_DATA_DIR from XDG_STATE_HOME" || no "dd xdg"
rm -f "$T/dd"
(env -u PAIN_DATA_DIR -u XDG_STATE_HOME HOME=/h "$K" --pass 2>/dev/null)
[ "$(sort -u "$T/dd")" = /h/.local/state/claude-setup ] && ok "PAIN_DATA_DIR default ~/.local/state" || no "dd home"
rm -f "$T/dd"
(PAIN_DATA_DIR=/keep "$K" --pass 2>/dev/null)
[ "$(sort -u "$T/dd")" = /keep ] && ok "PAIN_DATA_DIR kept when set" || no "dd kept"
rm -f "$T/bc"
(PAIN_DATA_DIR=/keep "$K" --pass 2>/dev/null)
[ "$(sort -u "$T/bc")" = /keep/cards-json-cache.json ] \
  && ok "--pass exports PAIN_BOARD_CACHE (#3494)" || no "bc: $(sort -u "$T/bc")"
grep -q 'PAIN_REWARDS_DIR' "$K" && no "PAIN_REWARDS_DIR still set" || ok "no PAIN_REWARDS_DIR line (#3116)"
[ "$fail" = 0 ]
