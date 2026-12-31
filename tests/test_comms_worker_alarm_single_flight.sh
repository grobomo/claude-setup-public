#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4622: worker_alarm() never runs worker-alarm inline. On an
# old cache, 4 parallel calls each return at once (<1 s) with the old
# copy while ONE background run of a 5 s stub is in flight; a cold
# cache answers "checking"; a failed run is stored as error.
# Usage: bash tests/test_comms_worker_alarm_single_flight.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/stub" <<'SH'
#!/usr/bin/env bash
echo run >> "$1"; sleep "$2"; echo "idle worker"; exit "$3"
SH
chmod +x "$T/stub"
echo ROUTE_ENABLED=1 > "$T/env"
export T
WORKER_ALARM_ENV="$T/env" python3 -I - \
  "${SRC:-$ROOT/modules/comms-app/serve-comms-app.py}" <<'PY'
import importlib.util, os, sys, threading, time
s = importlib.util.spec_from_file_location("m", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
T = os.environ["T"]; fails = 0
def check(ok, what):
    global fails
    print(("PASS " if ok else "FAIL ") + what)
    fails += not ok
def runs(f):
    try:
        return len(open(f).read().split())
    except OSError:
        return 0
def stub(name, secs, rc):
    os.environ["WORKER_ALARM_CMD"] = f"{T}/stub {T}/{name} {secs} {rc}"
    return f"{T}/{name}"
# 1: old cache, 4 parallel calls, slow stub
cnt = stub("a", 5, 0)
old = {"state": "ok", "lines": []}
m.ALARM_CACHE.update(t=time.time() - 999, v=old)
dts, vals = [], []
def call():
    t0 = time.time(); v = m.worker_alarm()
    dts.append(time.time() - t0); vals.append(v)
th = [threading.Thread(target=call) for _ in range(4)]
[x.start() for x in th]; [x.join() for x in th]
check(max(dts) < 1, "4 calls on old cache: max %.2fs (<1 s)" % max(dts))
check(all(v == old for v in vals), "each got the old copy")
time.sleep(1)
check(runs(cnt) == 1, "stub ran %d time(s) (want 1)" % runs(cnt))
time.sleep(5)
check(m.worker_alarm()["state"] == "alarm", "refresh filled the cache")
# 2: cold cache answers checking at once
cnt = stub("b", 1, 0); m.ALARM_CACHE.clear()
t0 = time.time(); v = m.worker_alarm()
check(v["state"] == "checking" and time.time() - t0 < 1,
      "cold cache: %s at once" % v["state"])
time.sleep(2)
# 3: failed run is stored (no false OK, #504) and backs off
cnt = stub("c", 0, 3)
m.ALARM_CACHE.update(t=time.time() - 999, v=old)
m.worker_alarm(); time.sleep(1)
check(m.ALARM_CACHE["v"]["state"] == "error", "failed run replaced the old OK with error")
m.worker_alarm(); time.sleep(1)
check(runs(cnt) == 1, "no retry within 15 s (%d run)" % runs(cnt))
sys.exit(1 if fails else 0)
PY
