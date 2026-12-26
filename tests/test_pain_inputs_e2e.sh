#!/bin/bash
# End-to-end: producer -> fill-pain-inputs -> sensor, one sensor per
# group (#2305, Phase 3 step 8 of wiki/plans/rebuild-phase-3-sensor-inputs.md).
# gh group = ci-failing, board group = past-due, host group =
# idle-with-work; each runs on healthy data (exit 0) and failing data
# (non-zero). Then the .heartbeat stamp goes through producer-heartbeat,
# fresh and aged. Stubs only: no network, a mktemp dir.
# idle-with-work runs with no args and reads router-worker-ticks.jsonl
# in PAIN_STATE_DIR (#2316). Do not call verify.py (#2300).
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
P=$root/modules/pain/producers S=$root/modules/pain/sensors
FILL=${FILL:-$root/tools/fill-pain-inputs}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
# chk MSG_OK MSG_BAD TEST_ARGS...: [ TEST_ARGS ] picks ok or bad.
chk() { if [ "${@:3}" ]; then ok "$1"; else bad "$2"; fi; }

mkdir -p "$t/bin" "$t/prod"
cat >"$t/bin/gh" <<'G'
#!/bin/bash
c=success; [ "$STUB_MODE" = fail ] && c=failure
echo "[{\"workflowName\":\"e2e-log\",\"headBranch\":\"main\",\"event\":\"push\",\"conclusion\":\"$c\",\"createdAt\":\"2026-12-22T10:00:00Z\"}]"
G
cat >"$t/bin/deadline" <<'D'
#!/bin/bash
d=$(date -d '+2 days' '+%Y-%m-%d %H:%M')
[ "$STUB_MODE" = fail ] && d=$(date -d '-2 days' '+%Y-%m-%d %H:%M')
echo "7  $d  open  stub deadline"
D
chmod +x "$t/bin/gh" "$t/bin/deadline"
ln -s "$P/ci-failing" "$t/prod/ci-failing"
ln -s "$P/past-due" "$t/prod/past-due"
ln -s "$P/idle-with-work" "$t/prod/idle-with-work"

for mode in ok fail; do
  in=$t/in-$mode
  if [ $mode = ok ]; then n=0; else n=3; fi
  st=$t/st-$mode; mkdir -p "$st"; a=$(date -d '-1 hour' +%s) b=$(date +%s)
  printf '{"t": %s, "w": "w1", "state": "no-cards", "queued_ok": %s}\n' \
    "$a" "$n" "$b" "$n" >"$st/router-worker-ticks.jsonl"
  printf '{"t": %s, "w": "w2", "state": "busy", "queued_ok": %s}\n' \
    "$b" "$n" >>"$st/router-worker-ticks.jsonl"
  out=$(PATH="$t/bin:$PATH" STUB_MODE=$mode DEADLINE_CMD=$t/bin/deadline \
    PAIN_STATE_DIR=$st \
    "$FILL" --inputs-dir "$in" --producers-dir "$t/prod" 2>&1)
  rc=$?
  chk "$mode: fill exit 0" "$mode: fill exit $rc: $out" $rc = 0
  for f in ci-failing past-due idle-with-work; do
    chk "$mode: $f written" "$mode: $f missing" -s "$in/$f"
  done
  for pair in ci-failing:PAIN_CI_RUNS_FILE past-due:PAIN_DEADLINES_FILE \
      idle-with-work:PAIN_IDLE_FILE; do
    s=${pair%%:*} v=${pair#*:}
    env -u PAIN_RAISE "$v=$in/$s" "$S/$s" x >/dev/null 2>&1; rc=$?
    if [ $mode = ok ]; then
      chk "ok: sensor $s exit 0" "ok: sensor $s exit $rc" $rc = 0
    else
      chk "fail: sensor $s exit $rc" "fail: sensor $s exit 0" $rc != 0
    fi
  done
done

hb=$t/in-ok/.heartbeat
chk "heartbeat stamp exists" "no heartbeat stamp" -f "$hb"
PAIN_HEARTBEAT_FILE=$hb "$S/producer-heartbeat" >/dev/null; rc=$?
chk "heartbeat fresh exit 0" "heartbeat fresh exit $rc" $rc = 0
touch -d '-30 minutes' "$hb" 2>/dev/null
PAIN_HEARTBEAT_FILE=$hb "$S/producer-heartbeat" >/dev/null; rc=$?
chk "heartbeat aged exit 2" "heartbeat aged exit $rc" $rc = 2

[ $fails = 0 ] && { echo "PASS test_pain_inputs_e2e"; exit 0; }
echo "$fails failed"; exit 1
