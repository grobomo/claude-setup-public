#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4352: the clock job runs check-sudo-log-span: a 7 h span writes
# exactly one master-log line, a 30 h span none.
R="$(cd "$(dirname "$0")/.." && pwd)"
J="$R/modules/clock/user-jobs.d/check-sudo-log-span"
[ -n "${JOB:-}" ] && J="$JOB"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/bash\necho "$@" >> "%s/log"\n' "$T" > "$T/ml"; chmod +x "$T/ml"
mk() { rm -f "$T"/s.log*; touch -d "$1 hours ago" "$T/s.log.1"; touch "$T/s.log"; }
run() { SUDO_LOG_GLOB="$T/s.log*" MASTER_LOG_CMD="$T/ml" bash "$J" >/dev/null; }
mk 7; run || { echo "FAIL exit short"; exit 1; }
[ "$(grep -c . "$T/log")" = 1 ] || { echo "FAIL want 1 line"; exit 1; }
grep -q ' 2 sudo-log-span' "$T/log" || { echo "FAIL not level 2"; exit 1; }
rm -f "$T/log"; mk 30; run || { echo "FAIL exit long"; exit 1; }
[ ! -s "$T/log" ] || { echo "FAIL long span wrote"; exit 1; }
CLOCK_JOBS_DIR="$R/modules/clock/user-jobs.d" python3 -I "$R/modules/clock/jobs.py" --list-jobs | grep -q "^check-sudo-log-span.every=96.*timeout=300$" || { echo "FAIL manifest"; exit 1; }
echo PASS
