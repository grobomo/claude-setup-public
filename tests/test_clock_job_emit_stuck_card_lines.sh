#!/bin/bash
# Test for the clock user job emit-stuck-card-lines (#2936): hourly manifest
# (every 60 ticks of 1 min, fast lane, #2936: the 15-min lane budget is full), executable, flock -n, runs the real tool against
# a fake board, listed by jobs.py.
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs-fast.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 60 ticks (hourly)" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m.get(\"every\")==60 and \"at\" not in m else 1)' '$J/emit-stuck-card-lines.json'"
chk "job is executable" "[ -x '$J/emit-stuck-card-lines' ]"
chk "job keeps the flock -n lock" "grep -q 'flock -n 9' '$J/emit-stuck-card-lines'"
printf '#!/bin/bash\necho "[{\\"number\\":5,\\"status\\":\\"Now\\",\\"state\\":\\"OPEN\\",\\"updated\\":\\"2020-01-01T00:00:00Z\\"}]"\n' >"$T/board"
chmod +x "$T/board"
run() { HOME="$T/home" XDG_STATE_HOME="$T/state" MASTER_LOG_JOURNAL=0 BOARD_CMD="$T/board" \
  STUCK_PRS_CMD="echo []" "$J/emit-stuck-card-lines" --run >"$T/out" 2>&1; }
mkdir -p "$T/home"
chk "job exits 0 and writes the card.stuck line" \
  "run && grep -q '\"kind\":\"card.stuck\"' '$T/state/claude-setup/master-log/master.jsonl'"
chk "manifest: timeout <= 10 (launcher, #3273)" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"timeout\"]<=10 else 1)' '$J/emit-stuck-card-lines.json'"
# #3273: no argument -> real start-detached-job with a fake systemd-run.
printf '#!/bin/sh\nprintf "%%s|" "$@" > %s/argv\n' "$T" >"$T/sdrun"
printf '#!/bin/sh\nexit 3\n' >"$T/sctl"; chmod +x "$T/sdrun" "$T/sctl"
chk "no argument: detached unit, RuntimeMaxSec >= 300, runs --run" \
  "SYSTEMD_RUN='$T/sdrun' SYSTEMCTL='$T/sctl' '$J/emit-stuck-card-lines' && grep -q -- '--unit=clock-emit-stuck-card-lines-run|' '$T/argv' && grep -oE 'RuntimeMaxSec=[0-9]+' '$T/argv' | awk -F= '\$2>=300{ok=1} END{exit !ok}' && grep -q '|/bin/bash|$J/emit-stuck-card-lines|--run|\$' '$T/argv'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^emit-stuck-card-lines'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
