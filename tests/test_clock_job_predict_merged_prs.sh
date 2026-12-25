#!/bin/bash
# Test (#3123): predict-merged-prs clock job builds the merged_prs
# series (each card once) and writes one predict line a day.
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L="$T/state/claude-setup/master-log"; mkdir -p "$L" "$T/home"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
# stub master-log: logs its args; copies the series the job built
printf '#!/bin/bash\necho "$*" >> "%s/calls"\n' "$T" > "$T/stub"; chmod +x "$T/stub"
# wrap python3 -I predict.py to capture the series file
mkdir -p "$T/bin"
printf '#!/bin/bash\nfor a in "$@"; do [ "$p" = --series ] && cp "$a" "%s/series"; p=$a; done\nexec /usr/bin/python3 "$@"\n' "$T" > "$T/bin/python3"; chmod +x "$T/bin/python3"
row() { printf '{"ts":"%s","part":"cards","kind":"%s","level":1,"subject":"%s"}\n' "$1" "$2" "$3"; }
{ row 2026-12-01T10:00:00Z good.card.merged 11
  row 2026-12-01T11:00:00Z good.card.merged 12
  row 2026-12-01T11:00:00Z card.merged 12; } > "$L/master.jsonl.1"
{ row 2026-12-02T10:00:00Z good.card.merged 13
  row 2026-12-02T12:00:00Z good.card.merged 11
  row 2026-12-04T09:00:00Z good.card.merged 14
  echo 'not json'; } > "$L/master.jsonl"
run() { HOME="$T/home" MASTER_LOG_DIR="$L" XDG_STATE_HOME="$T/state" MASTER_LOG_CMD="$T/stub" PATH="$T/bin:$PATH" "$J/predict-merged-prs" >"$T/out" 2>&1; }
chk "manifest: daily, timeout" "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"at\"] and m[\"timeout\"] else 1)' '$J/predict-merged-prs.json'"
chk "executable" "[ -x '$J/predict-merged-prs' ]"
chk "run 1 ok" "run"
chk "3 rows, each card once" "python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1])); sys.exit(0 if r==[{\"day\":\"2026-12-01\",\"actual\":2},{\"day\":\"2026-12-02\",\"actual\":1},{\"day\":\"2026-12-04\",\"actual\":1}] else 1)' '$T/series'"
today=$(date -u +%F)
chk "one predict line for today" "[ \$(wc -l <'$T/calls') = 1 ] && grep -q \"^add pain predict.merged_prs 1 $today \" '$T/calls'"
chk "run 2 same day adds no line" "run && [ \$(wc -l <'$T/calls') = 1 ]"
rm -f "$T/state/claude-setup/predict-merged-prs.day"
row "${today}T01:00:00Z" predict.merged_prs "$today" >> "$L/master.jsonl"
chk "stamp lost: log line stops a repeat" "run && [ \$(wc -l <'$T/calls') = 1 ]"
chk "listed by jobs.py" "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^predict-merged-prs'"
echo "$P passed, $F failed"; [ "$F" = 0 ]
