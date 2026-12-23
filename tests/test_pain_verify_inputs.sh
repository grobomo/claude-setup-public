#!/bin/bash
# #2300: verify.py passes the input paths to the sensor and refuses a stale,
# missing or future-dated input (never "cleared"). Usage: bash tests/test_pain_verify_inputs.sh
# V=path: verify.py to test (default: this repo's; a mutated copy in mutation runs).
D=$(cd "$(dirname "$0")/.." && pwd)
V=${V:-$D/modules/pain/verify.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/sensors" "$T/in"
# Sensor: exit 0 only if its file holds "good" (and records the paths it saw).
cat > "$T/sensors/past-due" <<'S'
#!/bin/bash
echo "$PAIN_DEADLINES_FILE" > "$PAIN_SEEN"
grep -q good "$PAIN_DEADLINES_FILE"
S
cat > "$T/sensors/resource-oom" <<'S'
#!/bin/bash
echo "$PAIN_MEMINFO_FILE" > "$PAIN_SEEN"
S
chmod +x "$T/sensors"/*
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
# run NAME [OFFSET_SECONDS_ADDED_TO_NOW]: prints "True"/"False" from cleared().
run() {
  PAIN_SEEN=$T/seen PAIN_INPUTS_DIR=${IN-$T/in} python3 -I - "$V" "$1" "$T/sensors" "${2:-0}" <<'P'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("verify", sys.argv[1])
v = importlib.util.module_from_spec(spec); spec.loader.exec_module(v)
print(v.cleared(sys.argv[2], "c1", sys.argv[3], now=time.time() + float(sys.argv[4])))
P
}
f=$T/in/past-due   # max age 600
echo good > "$f"
[ "$(run past-due)" = True ] && ok "fresh file: sensor runs and clears" || no "fresh file: sensor runs and clears"
[ "$(cat "$T/seen")" = "$f" ] && ok "sensor got PAIN_DEADLINES_FILE=INPUTS/past-due" || no "sensor got PAIN_DEADLINES_FILE=INPUTS/past-due"
rm -f "$T/seen"
[ "$(run past-due 590)" = True ] && ok "just under max age is fresh" || no "just under max age is fresh"
rm -f "$T/seen"
[ "$(run past-due 700)" = False ] && ok "stale file refused" || no "stale file refused"
[ ! -e "$T/seen" ] && ok "stale: sensor not run" || no "stale: sensor not run"
[ "$(run past-due -3600)" = False ] && ok "future-dated file refused" || no "future-dated file refused"
touch -d '1 hour ago' "$f"
[ "$(run past-due)" = False ] && ok "old mtime refused" || no "old mtime refused"
touch "$f"; rm -f "$f"
[ "$(run past-due)" = False ] && ok "missing file refused" || no "missing file refused"
echo good > "$f"
# Without an inputs dir nothing changes: the sensor runs on the caller's env.
echo good > "$T/own"
[ "$(IN="" PAIN_DEADLINES_FILE=$T/own run past-due)" = True ] && ok "no inputs dir: old behaviour" || no "no inputs dir: old behaviour"
# A sensor with no input file gets PAIN_MEMINFO_FILE (default /proc/meminfo).
[ "$(run resource-oom)" = True ] && [ "$(cat "$T/seen")" = /proc/meminfo ] && ok "meminfo path default" || no "meminfo path default"
# The table matches the plan: every sensor input has a max age there.
for n in ci-failing:300 past-due:600 idle-with-work:120 data-wiped-baseline:86400 tool-crash:120; do
  grep -q "\"${n%%:*}\", ${n##*:})" "$V" && ok "table ${n}" || no "table ${n}"
done
exit $fail
