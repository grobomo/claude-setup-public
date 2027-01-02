#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4966: check-clock-lane-room raises pain for a lane over 90%,
# none for a lane with room.
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d/check-clock-lane-room
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; ok() { echo "ok - $1"; }; no() { echo "FAIL - $1"; fail=1; }
printf '#!/bin/bash\necho "$@" >> %s/pain.log\n' "$T" > "$T/pain"
chmod +x "$T/pain"
mkdir "$T/slow" "$T/fast"
# fake full slow lane: 4 x 100 s -> 400/4 + 100 = 200 s of 210 s (95%)
for i in 0 1 2 3; do
  echo '{"every": 1, "timeout": 100}' > "$T/slow/j$i.json"
done
echo '{"every": 1, "timeout": 10}' > "$T/fast/f.json"
printf 'clock-user-jobs 0 210s x\nclock-user-fast 0 360s x\n' > "$T/c"
export JOBS_D=$T/slow FAST_D=$T/fast CLEANUPS=$T/c PAIN_RAISE_CMD=$T/pain
out=$(python3 "$J")
echo "$out"
grep -q 'clock-user-jobs warn' <<< "$out" && ok "full lane warns" || no "no warn"
[ "$(grep -c clock_lane_full "$T/pain.log")" = 1 ] && ok "one pain" || no "pain: $(cat "$T/pain.log" 2>/dev/null)"
grep -q 'subject clock-user-jobs' "$T/pain.log" && ok "pain names the lane" || no "subject"
rm -f "$T/pain.log"
printf 'clock-user-jobs 0 1500s x\nclock-user-fast 0 360s x\n' > "$T/c"
python3 "$J" >/dev/null
[ -e "$T/pain.log" ] && no "pain with room" || ok "no pain with room"
exit $fail
