#!/bin/bash
# Memory and restart guards for comms-app (#336). No network, fake gh.
# shellcheck disable=SC2016  # check() evals single-quoted tests on purpose
#  U*: the unit never gives up and has room for app + gh children
#  C*: ISSUE_CACHE and IMG_CACHE (bytes) are bounded; at most 2 gh calls run at once
#  S1: soak: memory stays flat while the app is polled
# SOAK_SECONDS (default 20) sets the soak length; 1800 = 30 min.
# Sources: systemd.unit(5) StartLimitIntervalSec=,
# systemd.service(5) RestartSteps=, RestartMaxDelaySec=.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/serve-comms-app.py; UNIT=$D/comms-app.service
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
UNIT=${UNIT_FILE:-$UNIT}  # a test may point at a mutant copy
val() { sed -n "s/^$1=//p" "$UNIT" | head -1; }
mb() { case $1 in *M) echo "${1%M}";; *G) echo $((${1%G}*1024));; *) echo 0;; esac; }

check "U1 start limit off: the unit never gives up" '[ "$(val StartLimitIntervalSec)" = 0 ]'
check "U2 back-off set: RestartSteps and RestartMaxDelaySec" '[ "$(val RestartSteps)" -gt 0 ] && [ -n "$(val RestartMaxDelaySec)" ]'
check "U3 Restart=always (SIGTERM is a clean exit; on-failure left it down 67 min, #1615)" '[ "$(val Restart)" = always ]'
check "U4 MemoryMax at least 120M (app 30M + 2 gh 48M)" '[ "$(mb "$(val MemoryMax)")" -ge 120 ]'
check "U5 MemoryHigh below MemoryMax (slow down before kill)" '[ "$(mb "$(val MemoryHigh)")" -lt "$(mb "$(val MemoryMax)")" ] && [ "$(mb "$(val MemoryHigh)")" -gt 0 ]'
check "U7 OOMScoreAdjust is negative (#1621)" '[ "$(val OOMScoreAdjust)" -lt 0 ]'
check "U8 MemoryMin set and below MemoryHigh (#1621)" '[ "$(mb "$(val MemoryMin)")" -gt 0 ] && [ "$(mb "$(val MemoryMin)")" -lt "$(mb "$(val MemoryHigh)")" ]'
check "U9 CPUWeight and IOWeight above the default 100 (#4946)" '[ "$(val CPUWeight)" -gt 100 ] && [ "$(val IOWeight)" -gt 100 ]'
if command -v systemd-analyze >/dev/null; then
  mkdir -p "$T/xdg"
  out=$(XDG_RUNTIME_DIR=$T/xdg systemd-analyze verify --user "$UNIT" 2>&1 | grep -iE "unknown|invalid|failed to parse|bad")
  check "U6 systemd-analyze verify: no unknown or bad setting" '[ -z "$out" ]'
fi

# in-process: load the module, stub the slow parts
cat > "$T/inproc.py" <<'P'
import importlib.util, os, sys, threading, time
sp = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
m._gh_real = m.gh
m.issue = lambda n, show=5: {"n": n, "pad": "x" * 1000}
m.issue_ttl = lambda: 60
for n in range(1, 101):
    m.issue_cached(n, 5)
    m.issue_cached(n, 50)
print("cache", len(m.ISSUE_CACHE), "max", m.ISSUE_CACHE_MAX)
print("newest-kept", (100, 50) in m.ISSUE_CACHE, "oldest-gone", (1, 5) not in m.ISSUE_CACHE)
# picture cache: 30 pictures of 1 MB must stay within IMG_CACHE_BYTES
import base64
m.SKETCH_REPO = "p/q"
m.gh = lambda path: {"content": base64.b64encode(path[-6:].encode() * ((1 << 20) // 6 + 1)).decode()}
got = [m.picture(f"images/p{i:02d}.png") for i in range(30)]
print("img-bytes-ok", sum(map(len, m.IMG_CACHE.values())) <= m.IMG_CACHE_BYTES,
      "newest-kept", "images/p29.png" in m.IMG_CACHE, "oldest-gone", "images/p00.png" not in m.IMG_CACHE,
      "right-bytes", got[29][:6] == b"29.png" and m.picture("images/p29.png") == got[29])
m.gh = m.__dict__["_gh_real"]
# concurrency of gh(): the fake counts running copies in a dir
m.GH = sys.argv[2]
ts = [threading.Thread(target=lambda: m.gh("x")) for _ in range(8)]
[t.start() for t in ts]; [t.join() for t in ts]
print("peak", open(sys.argv[3]).read().strip())
P
cat > "$T/slowgh" <<'G'
#!/bin/bash
# counts how many copies run at the same time; keeps the peak
mkdir -p "$RUNDIR"; touch "$RUNDIR/$$"
n=$(ls "$RUNDIR" | wc -l)
( flock 9; p=$(cat "$PEAK" 2>/dev/null || echo 0); [ "$n" -gt "$p" ] && echo "$n" > "$PEAK" ) 9>"$PEAK.lock"
sleep 0.3; rm -f "$RUNDIR/$$"; echo null
G
chmod +x "$T/slowgh"
out=$(RUNDIR=$T/run PEAK=$T/peak COMMS_REPO=o/r STATE_DIR=$T/st python3 -I "$T/inproc.py" "$S" "$T/slowgh" "$T/peak" 2>&1)
check "C1 issue cache holds at most ISSUE_CACHE_MAX (20) of 200 keys" 'echo "$out" | grep -q "^cache 20 max 20$"'
check "C2 cache drops the oldest, keeps the newest" 'echo "$out" | grep -q "^newest-kept True oldest-gone True$"'
check "C4 picture cache stays within IMG_CACHE_BYTES, oldest out" 'echo "$out" | grep -q "^img-bytes-ok True newest-kept True oldest-gone True right-bytes True$"'
check "C3 8 threads call gh(): at most 2 run at once" 'echo "$out" | grep -q "^peak [12]$"'

# soak: poll the app, compare RSS after warm-up with the end
cp "$D/tests/fake-gh.py" "$T/gh"; chmod +x "$T/gh"; mkdir -p "$T/st" "$T/wiki"
# shellcheck source=/dev/null
. "$D/tests/lib/free_port.sh"; P=$(free_port)
export GH=$T/gh STATE_DIR=$T/st COMMS_REPO=o/r BIND=127.0.0.1 PORT=$P POSTED=$T/posted COMMS_PEOPLE='127.0.0.1=user1' WG_PEOPLE_FILE=$T/nowg WIKI_HTML=$T/wiki SKETCH_REPO=p/q COMMS_LIVE_DIR=$T/live GSU_LOG_DIR=$T/g CLAUDE_STATUS_DIRS=$T/st2 SCHED_CMD=/bin/true
printf '#1 [Next] a\n' > "$T/st/board-snapshot.txt"
python3 -I "$S" > "$T/log" 2>&1 & PID=$!
for _ in $(seq 30); do curl -s -o /dev/null "http://127.0.0.1:$P/" && break; sleep 0.3; done
rss() { awk '/VmRSS/{print $2}' "/proc/$PID/status"; }
poll() { for u in / /api/list "/api/list?fresh=1" /api/status /api/feed "/api/issue/8?show=7" /api/approvals /api/recent /activity /schedule /api/img/images/a1.png; do curl -s -o /dev/null "http://127.0.0.1:$P$u"; done; }
end=$((SECONDS + ${SOAK_SECONDS:-20})); warm=$((SECONDS + ${SOAK_SECONDS:-20} / 4))
while [ $SECONDS -lt $warm ]; do poll; done
r0=$(rss)
while [ $SECONDS -lt $end ]; do poll; done
r1=$(rss); out="warm ${r0} kB, end ${r1} kB"
check "S1 soak: RSS grew at most 3 MB after warm-up ($out)" '[ $((r1 - r0)) -le 3072 ]'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
