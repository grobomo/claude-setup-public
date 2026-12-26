#!/bin/bash
# tools/report-clock-job-times: pairing, p95, max, timeout, SLOW flag (#3272)
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=${RCJT_TOOL:-$R/tools/report-clock-job-times}
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
has() { grep -q -- "$2" <<<"$1" && ok "$3" || { bad "$3"; echo "$1" | sed 's/^/   /'; }; }
ev() { echo "{\"kind\": \"$1\", \"level\": 1, \"part\": \"jobs\", \"subject\": \"$2\", \"ts\": \"2026-12-20T$3Z\"}"; }
{
  ev job.started fast 08:00:00; ev job.done fast 08:00:02
  ev job.started fast 08:01:00; ev job.done fast 08:01:04
  ev job.started slow 08:00:00; ev job.failed slow 08:00:40
  ev job.started slow 08:02:00; ev job.done slow 08:02:10
  ev job.started orphan 08:03:00
  ev job.done lone 08:04:00
} >"$W/m.jsonl"
mkdir "$W/j"; echo '{"timeout": 60}' >"$W/j/slow.json"; echo '{"timeout": 600}' >"$W/j/fast.json"
out=$(python3 -I "$T" --log "$W/m.jsonl" --jobs-dir "$W/j")
has "$out" '^fast  *2  *4.0  *4.0  *600 *$' "fast: 2 runs, p95 4, max 4, timeout 600, no flag"
has "$out" '^slow  *2  *40.0  *40.0  *60  *SLOW' "slow: p95 40 > 30 flagged"
echo "$out" | grep -q 'orphan\|lone' && bad "unpaired lines skipped" || ok "unpaired lines skipped"
python3 -I "$T" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok "usage exit 2" || bad "usage exit 2"
[ $fails = 0 ] && echo PASS || { echo "$fails FAILED"; exit 1; }
