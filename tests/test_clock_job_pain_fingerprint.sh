#!/bin/bash
# #2676: a job that fails on two ticks gives ONE hub case
# (signal_count 2); another failing job gets its own case.
# Real hub (modules/hub/hub.py --test-mode) on a temp socket.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d) || exit 1
trap 'kill $pid 2>/dev/null; rm -rf "$T"' EXIT
python3 -I modules/hub/hub.py --socket "$T/s" \
    --db "$T/db" --test-mode >"$T/log" 2>&1 &
pid=$!
for _ in $(seq 50); do
    [ -S "$T/s" ] && break; sleep 0.1
done
[ -S "$T/s" ] || { echo "FAIL: hub did not start"; cat "$T/log"; exit 1; }
T=$T python3 -I - <<'PY'
import os, sys
sys.path[:0] = ["modules/clock", "modules/hub"]
import jobs, tick
T = os.environ["T"]
hub = tick.Hub(T + "/s", token="clock")
bad = {"name": "a", "error": None, "path": "/bin/false",
       "timeout": 5, "memory_max": None}
for n in (1, 2):
    assert jobs.run_job(bad, T + "/st", hub, n) == "failed"
assert jobs.run_job(dict(bad, name="b"), T + "/st", hub, 1) == "failed"
cs = [c for c in hub.call("GET", "/cases")["cases"]
      if c["kind"] == "clock-job-failed" and c["state"] != "closed"]
got = sorted((c.get("fingerprint"), c.get("signal_count")) for c in cs)
want = [("clock-job-failed:a", 2), ("clock-job-failed:b", 1)]
print("cases:", got)
sys.exit(0 if got == want else "FAIL: want %s" % want)
PY
rc=$?
[ $rc = 0 ] && echo "ok: clock job pain fingerprint" || echo "FAIL"
exit $rc
