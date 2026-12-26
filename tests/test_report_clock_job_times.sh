#!/bin/bash
# tools/report-clock-job-times: times from done lines, p95, max,
# timeout, SLOW flag, several jobs dirs (#3272, card LX of #1728)
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=${RCJT_TOOL:-$R/tools/report-clock-job-times}
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
has() { grep -q -- "$2" <<<"$1" && ok "$3" || { bad "$3"; echo "$1" | sed 's/^/   /'; }; }
ev() { echo "{\"kind\": \"$1\", \"level\": 1, \"msg\": \"$4\", \"part\": \"jobs\", \"subject\": \"$2\", \"ts\": \"2026-12-20T$3Z\"}"; }
{
  ev job.started fast 08:00:00 "started (tick 1)"
  ev job.done fast 08:00:02 "ok in 2.0 s"
  ev job.done fast 08:01:04 "ok in 4.0 s"
  ev job.started ten 08:00:00 "started (tick 1)"
  ev job.done ten 08:10:00 "ok in 2.0 s"
  ev job.failed slow 08:00:40 "timed out after 40s"
  ev job.done slow 08:02:10 "ok in 10.0 s"
  ev job.failed slow 08:03:00 "exit 3. boom"
  ev job.started orphan 08:03:00 "started (tick 2)"
  ev job.done old 08:04:00 "ok"
} >"$W/m.jsonl"
mkdir "$W/j" "$W/k"
echo '{"timeout": 60}' >"$W/j/slow.json"
echo '{"timeout": 600}' >"$W/k/fast.json"
echo '{"timeout": 5}' >"$W/k/slow.json"
out=$(python3 -I "$T" --log "$W/m.jsonl" --jobs-dir "$W/j" --jobs-dir "$W/k")
has "$out" '^fast  *2  *4.0  *4.0  *600 *$' "fast: time from done line; timeout from 2nd dir"
has "$out" '^ten  *1  *2.0  *2.0  *60 *$' "ten: 10 min gap but 'ok in 2.0 s' -> 2.0"
has "$out" '^slow  *2  *40.0  *40.0  *60  *SLOW' "slow: timed out 40s counted; 1st dir wins"
echo "$out" | grep -q 'orphan\|old' && bad "lines with no time skipped" || ok "lines with no time skipped"
python3 -I "$T" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok "usage exit 2" || bad "usage exit 2"
[ $fails = 0 ] && echo PASS || { echo "$fails FAILED"; exit 1; }
