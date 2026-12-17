#!/bin/bash
# Tests for tools/route_admission.py (#660): admit() with numbers,
# gather()/shadow_tick() with fake /proc and cgroup v2 files.
# Usage: bash tests/test_route_admission.sh   (M=path: mutated copy)
D=$(cd "$(dirname "$0")/.." && pwd)
M=${M:-$D/tools/route_admission.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp "$M" "$T/route_admission.py"
mkdir -p "$T/modules/monitoring/health-checks"
cp -r "$D/modules/monitoring/health-checks/checks" "$T/modules/monitoring/health-checks/"
mkdir -p "$T/tools"; cp "$T/route_admission.py" "$T/tools/"
PYTHONDONTWRITEBYTECODE=1 python3 -I - "$T" <<'PY'
import json, os, sys
T = sys.argv[1]
sys.path.insert(0, T + "/tools")
import route_admission as ra
P = F = 0
def chk(name, cond, info=""):
    global P, F
    if cond: P += 1; print("PASS ", name)
    else: F += 1; print("FAIL ", name, info)

MI = {"avail_mb": 1200}
PSI = {"full_avg60": 1.0, "pswpin_delta": 0}
def cfg(**k):
    c = {"mode": "auto", "cap": 3, "queued": 5, "last_start": None}
    c.update(k); return c
old = lambda rss=450: {"rss_mb": rss, "started": 0}
NOW = 10000

# scale up
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg())
chk("A1 scale up: room, quiet PSI, settled", a, why)
# hold
a, why = ra.admit({"avail_mb": 700}, PSI, {}, [old()], NOW, cfg())
chk("A2 hold: 700-300 < 450 MB", not a and why.startswith("ram"), why)
a, why = ra.admit({"avail_mb": 750}, PSI, {}, [old()], NOW, cfg())
chk("A3 edge: exactly 450 free allows", a, why)
# count
a, why = ra.admit(MI, PSI, {}, [old(), old(), old()], NOW, cfg())
chk("A4 cap 3 reached", not a and why.startswith("count"), why)
a, why = ra.admit(MI, PSI, {}, [old(), old()], NOW, cfg(queued=2))
chk("A5 running 2, queued 2, cap 3: rule 1 passes (#808)", a, why)
a, why = ra.admit(MI, PSI, {}, [], NOW, cfg(queued=0))
chk("A6 nothing queued: denied no work (#808)", not a and why.startswith("no work"), why)
# settle
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(last_start=NOW - 179))
chk("A7 settle: 179 s since last start holds", not a and why.startswith("settle"), why)
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(last_start=NOW - 180))
chk("A8 settle: 180 s allows", a, why)
# PSI and swap
a, why = ra.admit(MI, {"full_avg60": 10.0, "pswpin_delta": 0}, {}, [old()], NOW, cfg())
chk("A9 PSI at the threshold holds (must be below)", not a and "psi" in why, why)
a, why = ra.admit(MI, {"full_avg60": 9.9, "pswpin_delta": 0}, {}, [old()], NOW, cfg())
chk("A10 PSI just below allows", a, why)
a, why = ra.admit(MI, {"full_avg60": 0, "pswpin_delta": 200}, {}, [old()], NOW, cfg())
chk("A11 swap-in at the limit, no PSI number: holds (safe)", not a and "swap" in why, why)
# flapping PSI trace: each tick decides alone, no start while high
trace = [1, 12, 2, 15, 3, 11, 0.5]
res = [ra.admit(MI, {"full_avg60": v, "pswpin_delta": 0}, {}, [old()], NOW + i, cfg())[0]
       for i, v in enumerate(trace)]
chk("A12 flapping PSI: allow only on the low ticks", res == [v < 10 for v in trace], res)
# ramp-up charge
young = {"rss_mb": 100, "started": NOW - 60}
a, why = ra.admit({"avail_mb": 1000}, PSI, {}, [young], NOW, cfg())
chk("A13 ramp-up: young worker charged 350 MB -> hold", not a and why.startswith("ram"), why)
a, why = ra.admit({"avail_mb": 1000}, PSI, {}, [{"rss_mb": 100, "started": NOW - 181}], NOW, cfg())
chk("A14 same worker older than 3 min is not charged", a, why)
a, why = ra.admit({"avail_mb": 1000}, PSI, {}, [{"rss_mb": 600, "started": NOW - 60}], NOW, cfg())
chk("A15 charge never negative (RSS above estimate)", a, why)
# estimate: p95 larger than MemoryHigh wins
a, why = ra.admit({"avail_mb": 800}, PSI, {}, [old()], NOW, cfg(p95_mb=600))
chk("A16 p95 peak above the slice limit is the estimate", not a, why)
# user slice
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(slice_headroom_mb=400))
chk("A17 user-slice headroom too small holds", not a and "slice" in why, why)
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(slice_headroom_mb=450))
chk("A18 user-slice headroom enough allows", a, why)
# learned ceiling
L = {"oom_at": NOW - 60, "running": 3}
a, why = ra.admit(MI, PSI, {}, [old(), old()], NOW, cfg(learned=L))
chk("A19 after OOM at 3 running: ceiling 2, so 2 running holds", not a and "ceiling" in why, why)
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(learned=L))
chk("A20 ... but 1 running may grow to 2", a, why)
chk("A21 ceiling at +29 min is still running-1", ra.ceiling(L, 2, L["oom_at"] + 1799) == 2)
chk("A22 ceiling at +30 min: +1", ra.ceiling(L, 2, L["oom_at"] + 1800) == 3)
chk("A23 ceiling +1 more per quiet hour", ra.ceiling(L, 2, L["oom_at"] + 1800 + 3600) == 4)
chk("A24 ceiling floor 1 (OOM with 1 running)", ra.ceiling({"oom_at": 5, "running": 1}, 1, 6) == 1)
chk("A25 no OOM seen: no ceiling", ra.ceiling(None, 2, NOW) is None)
a, why = ra.admit(MI, PSI, {"user-1002.slice": 1}, [old()], NOW, cfg())
chk("A26 an OOM in this tick holds at once (running 1, ceiling 1)", not a, why)
# non-OOM 137: no counter delta -> no learning
chk("A27 exit 137 without oom_kill delta learns nothing",
    ra.learn({}, {"user-1002.slice": 0}, 2, NOW) == {})
chk("A28 oom delta learns running count", ra.learn({}, {"u": 2}, 3, NOW) == {"oom_at": NOW, "running": 3})
# missing PSI / meminfo -> static
a, why = ra.admit(MI, None, {}, [old()], NOW, cfg())
chk("A29 missing PSI: static 2 allows the 2nd", a and why.startswith("failsafe"), why)
a, why = ra.admit(MI, None, {}, [old(), old()], NOW, cfg())
chk("A30 missing PSI: static 2 holds the 3rd", not a and why.startswith("failsafe"), why)
a, why = ra.admit(None, PSI, {}, [old(), old()], NOW, cfg())
chk("A31 missing meminfo: static", not a and why.startswith("failsafe"), why)
# pinned
chk("A32 unset = auto", ra.parse_max(None) == "auto")
chk("A33 number pinned", ra.parse_max("2") == 2 and ra.parse_max(" 4 ") == 4)
chk("A34 junk and 0 pin the static count", ra.parse_max("x") == 2 and ra.parse_max("0") == 2 and ra.parse_max("") == 2)
a, why = ra.admit(MI, PSI, {}, [old(), old()], NOW, cfg(mode=2))
chk("A35 kill switch 2: ignores RAM, holds the 3rd", not a and why.startswith("pinned"), why)

# files: fake /proc and cgroup v2
def w(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write(text)
cg, pr = T + "/cg", T + "/proc"
W = cg + "/user.slice/user-1002.slice"
def fake(avail_kb=2000000, full=1.0, swin=100, oom=0, psi=True):
    w(pr + "/meminfo", f"MemAvailable: {avail_kb} kB\n")
    w(pr + "/vmstat", f"pswpin {swin}\n")
    if psi:
        w(pr + "/psi", f"some avg10=1 avg60=2 avg300=0 total=1\nfull avg10=0 avg60={full} avg300=0 total=1\n")
    elif os.path.exists(pr + "/psi"): os.remove(pr + "/psi")
    w(cg + "/cgroup.controllers", "memory\n")
    w(W + "/memory.events", f"oom_kill {oom}\noom_group_kill 0\n")
    w(W + "/memory.peak", str(300 * 1048576) + "\n")
    w(cg + "/user.slice/memory.max", str(2000 * 1048576) + "\n")
    w(cg + "/user.slice/memory.current", str(800 * 1048576) + "\n")
os.environ.update(MEMINFO=pr + "/meminfo", VMSTAT=pr + "/vmstat", PSI_MEMORY=pr + "/psi",
                  CGROUP_ROOT=cg)
H = T + "/h.jsonl"
env = {"state_path": T + "/s.json", "history_path": H, "ROUTE_MAX_RUNNING": None,
       "PSI_CPU": T + "/no-cpu-psi"}  # #735: never the host file
def rows(): return [json.loads(l) for l in open(H)]
fake()
r1 = ra.shadow_tick(NOW, [("nobody-x", NOW - 999)], 3, env, cg)
chk("B1 healthy fake files: allow, row logged", r1["allow"] and rows()[-1]["kind"] == "admission-shadow", r1)
chk("B2 row says what the static count would do", r1["static_allow"] is True)
fake(oom=1); r2 = ra.shadow_tick(NOW + 60, [("nobody-x", NOW - 999)], 3, env, cg)
chk("B3 oom_kill counter went up: hold", not r2["allow"] and "ceiling" in r2["reason"], r2)
fake(oom=0); r3 = ra.shadow_tick(NOW + 120, [("nobody-x", NOW - 999)], 3, env, cg)
chk("B4 counter reset (restart): no phantom OOM, ceiling from B3 stays", "ceiling" in r3["reason"], r3)
fake(oom=0, psi=False)
r4 = ra.shadow_tick(NOW + 7200, [("nobody-x", NOW - 999)], 3, env, cg)
chk("B5 no /proc/pressure: fail-safe static", r4["reason"].startswith("failsafe"), r4)
os.remove(cg + "/cgroup.controllers"); fake(); os.remove(cg + "/cgroup.controllers")
r5 = ra.shadow_tick(NOW + 7300, [], 3, env, cg)
chk("B6 cgroup v1 (no cgroup.controllers): fail-safe", r5["reason"].startswith("failsafe"), r5)
fake(); w(pr + "/meminfo", "garbage\n")
r6 = ra.shadow_tick(NOW + 7400, [], 3, env, cg)
chk("B7 unreadable meminfo: fail-safe, no crash", r6["reason"].startswith("failsafe"), r6)
env2 = dict(env, history_path="/proc/nope/h")
ra.shadow_tick(NOW, [], 1, env2, cg)
chk("B8 history not writable: no exception", True)
fake(); env3 = dict(env, ROUTE_MAX_RUNNING="2")
r7 = ra.shadow_tick(NOW + 8000, [], 3, env3, cg)
chk("B9 pinned mode logged", r7["mode"] == 2, r7)
fake(); env4 = dict(env, accounts=1)
r8 = ra.shadow_tick(NOW + 9000, [("nobody-x", NOW - 999)], 3, env4, cg)
chk("B10 all accounts busy, RAM ok, card waits: held no-account (#662)",
    r8["allow"] and r8["held"] == "no-account" and r8["accounts"] == 1, r8)
r9 = ra.shadow_tick(NOW + 9100, [("nobody-x", NOW - 999)], 3, dict(env, accounts=2), cg)
chk("B11 a free account: not held (#662)", r9["held"] == "", r9)
r10 = ra.shadow_tick(NOW + 9200, [], 3, env, cg)
chk("B12 caller gave no accounts: no held field (#662)", "held" not in r10, r10)

# #702: only worker slices feed the estimate; one sample per peak value
import pwd
me = pwd.getpwuid(os.getuid())
WS = cg + f"/user.slice/user-{me.pw_uid}.slice"   # this user = the worker
MG = cg + "/user.slice/user-99999.slice"            # not a worker (manager)
MB = 1048576
def fake702(wpeak=452, mpeak=1934, wmax=str(600 * MB)):
    fake()
    for d, pk in ((WS, wpeak), (MG, mpeak)):
        w(d + "/memory.events", "oom_kill 0\noom_group_kill 0\n")
        w(d + "/memory.peak", f"{pk * MB}\n")
    w(WS + "/memory.max", wmax + "\n"); w(MG + "/memory.max", "max\n")
env7 = dict(env, state_path=T + "/s702.json", workers=[me.pw_name, "no-such-user-x"])
st = lambda: json.load(open(env7["state_path"]))
fake702()
ra.shadow_tick(NOW, [], 3, env7, cg)
chk("C1 manager slice peak 1934 ignored, worker 452 kept", st()["peaks"] == [452], st()["peaks"])
for i in range(5):
    ra.shadow_tick(NOW + 60 * (i + 1), [], 3, env7, cg)
chk("C2 repeated ticks, same memory.peak: one sample", st()["peaks"] == [452], st()["peaks"])
fake702(wpeak=500); ra.shadow_tick(NOW + 600, [], 3, env7, cg)
chk("C3 a new peak value is a new sample", st()["peaks"] == [452, 500], st()["peaks"])
ra.shadow_tick(NOW + 660, [], 3, dict(env7, workers=None), cg)
chk("C4 no worker list: nothing recorded", st()["peaks"] == [452, 500], st()["peaks"])
# cap at MemoryMax
a, why = ra.admit({"avail_mb": 1000}, PSI, {}, [], NOW, cfg(p95_mb=1934, worker_max_mb=600))
chk("C5 estimate capped at worker MemoryMax 600", a and "600" in why, why)
a, why = ra.admit({"avail_mb": 1000}, PSI, {}, [], NOW, cfg(p95_mb=1934))
chk("C6 no MemoryMax known: p95 rules (old behaviour)", not a, why)
chk("C7 worker_max_mb reads 600, skips 'max' and unknown",
    ra.worker_max_mb(cg, ra.worker_slices(env7["workers"]) | {"user-99999.slice"}) == 600)
# poisoned pre-#702 state: 200 x 1934 -> reset; the gate allows with 0 running
json.dump({"peaks": [1934] * 200}, open(env7["state_path"], "w"))
fake702(); r = ra.shadow_tick(NOW + 9999, [], 3, env7, cg)
chk("C8 old poisoned state dropped, worker peak kept", st()["peaks"] == [452], st()["peaks"])
chk("C9 0 running, 1650 MB free: allow (old code: 1650 < 1934, hold)", r["allow"], r)
# #815: exit-137 row for tools/report-admission-shadow
import tempfile
import atexit, shutil
_hd = tempfile.mkdtemp()
atexit.register(shutil.rmtree, _hd, True)  # #1097: no leak
_h = os.path.join(_hd, "sub", "h.jsonl")
ra.log_oom_kill(_h, 123, 77, "w"); ra.log_oom_kill(_h, 124, 78, "w")
_r = [json.loads(x) for x in open(_h)]
chk("D1 oom-kill rows appended", [x["card"] for x in _r] == [77, 78] and _r[0]["kind"] == "oom-kill", _r)
ra.log_oom_kill("/proc/nope/h.jsonl", 1, 1, "w")
chk("D2 unwritable path does not raise", True)
# #816: count cap follows the roster
W4 = ["claude2", "claude3", "claude4", "claude5"]
env16 = dict(env, workers=W4)
run = lambda n: [("nobody-x", NOW - 999)] * n
chk("E1 cap unset: cap = 4 workers", ra.count_cap(env16) == 4)
chk("E2 cap unset, no worker list: 3", ra.count_cap(env) == 3 and ra.count_cap(dict(env, workers=[])) == 3)
chk("E3 cap env wins", ra.count_cap(dict(env16, ROUTE_MAX_RUNNING_CAP="3")) == 3)
fake(); r = ra.shadow_tick(NOW + 20000, run(3), 5, env16, cg)
chk("E4 4 workers, running 3: count passes", r["allow"], r)
fake(); r = ra.shadow_tick(NOW + 20100, run(4), 5, env16, cg)
chk("E5 4 workers, running 4: count: running 4 >= 4", not r["allow"] and r["reason"] == "count: running 4 >= 4", r)
fake(); r = ra.shadow_tick(NOW + 20200, run(3), 5, dict(env16, ROUTE_MAX_RUNNING_CAP="3"), cg)
chk("E6 cap env 3: fixed 3 holds running 3", not r["allow"] and r["reason"] == "count: running 3 >= 3", r)
fake(); r = ra.shadow_tick(NOW + 20300, run(2), 5, dict(env16, ROUTE_MAX_RUNNING="2"), cg)
chk("E7 kill switch 2 beats 4 workers", not r["allow"] and r["reason"].startswith("pinned"), r)
fake(); r = ra.shadow_tick(NOW + 20400, run(2), 5, dict(env16, ROUTE_MAX_RUNNING="2", ROUTE_MAX_RUNNING_CAP="9"), cg)
chk("E8 kill switch 2 beats cap 9", not r["allow"] and r["reason"].startswith("pinned"), r)
# #941: swap-in is a RATE (pages/min), not pages since the last sample
chk("F1 rate: 400 pages over 1 h = 7/min", ra.swapin_rate(400, NOW, NOW + 3600) == 7)
chk("F2 rate: short gap counts as 1 min", ra.swapin_rate(5, NOW, NOW + 1) == 5)
chk("F3 rate: no earlier sample: delta as is", ra.swapin_rate(40, None, NOW) == 40)
chk("F4 rate: burst in a short gap still trips", ra.swapin_rate(300, NOW, NOW + 60) == 300)
env5 = {"state_path": T + "/s5.json", "history_path": T + "/h5.jsonl", "ROUTE_MAX_RUNNING": None,
        "PSI_CPU": T + "/no-cpu-psi"}
fake(swin=1000); ra.shadow_tick(NOW, [("nobody-x", NOW - 999)], 3, env5, cg)       # baseline
fake(swin=1400); r = ra.shadow_tick(NOW + 3600, [("nobody-x", NOW - 999)], 3, env5, cg)
chk("F5 +400 pages after a 1 h gap with RAM free: allowed (was held)", r["allow"], r)
fake(swin=3400); r = ra.shadow_tick(NOW + 3660, [("nobody-x", NOW - 999)], 3, env5, cg)
chk("F6 +2000 pages in 1 min: held, rate in the reason",
    not r["allow"] and "swap-in 2000 pages/min >= 200" in r["reason"], r)
a, why = ra.admit(MI, {"full_avg60": 0, "pswpin_delta": 900, "pswpin_per_min": 5}, {}, [old()], NOW, cfg())
chk("F7 admit judges the rate, not the raw delta", a, why)
# #945: swap-in holds only together with a PSI "some" stall
def sw(rate, some): return {"full_avg60": 0, "some_avg60": some, "pswpin_delta": 0, "pswpin_per_min": rate}
a, why = ra.admit(MI, sw(5000, 0), {}, [old()], NOW, cfg())
chk("G1 swap-in high + PSI some 0: allowed", a, why)
a, why = ra.admit(MI, sw(5000, 2), {}, [old()], NOW, cfg())
chk("G2 swap-in high + PSI some 2: held", not a and "swap-in 5000" in why and "some avg60 2" in why, why)
a, why = ra.admit(MI, sw(5000, 0.99), {}, [old()], NOW, cfg())
chk("G3 PSI some just below 1.0: allowed", a, why)
a, why = ra.admit(MI, sw(5000, 1.0), {}, [old()], NOW, cfg())
chk("G4 PSI some at 1.0: held", not a, why)
a, why = ra.admit(MI, sw(199, 50), {}, [old()], NOW, cfg())
chk("G5 swap-in low + PSI high: allowed (full rule alone judges)", a, why)
a, why = ra.admit(MI, sw(5000, 2), {}, [old()], NOW, cfg(swapin_psi_min=3))
chk("G6 cfg swapin_psi_min=3: some 2 allowed", a, why)
fake(swin=1000, full=0.0); ra.shadow_tick(NOW + 9000, [("nobody-x", NOW - 999)], 3, dict(env5, state_path=T + "/s6.json"), cg)
fake(swin=9000, full=0.0); r = ra.shadow_tick(NOW + 9060, [("nobody-x", NOW - 999)], 3, dict(env5, state_path=T + "/s6.json"), cg)
chk("G7 gather: real files, some avg60=2 -> held", not r["allow"] and "some avg60 2" in r["reason"], r)
# #735 rule 4c: CPU PSI some avg300, shadow like the rest
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(cpu_some_avg300=59.9))
chk("CP1 cpu psi 59.9 < 60: allowed", a, why)
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(cpu_some_avg300=60))
chk("CP2 cpu psi at 60: held", not a and why == "cpu: psi some avg300 60 >= 60", why)
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(cpu_some_avg300=None))
chk("CP3 no cpu psi (missing file): rule skipped", a, why)
a, why = ra.admit(MI, PSI, {}, [old()], NOW, cfg(cpu_some_avg300=70, cpu_psi_max=80))
chk("CP4 cfg cpu_psi_max=80: 70 allowed", a, why)
w(T + "/cpu", "some avg10=84.05 avg60=77.04 avg300=65.20 total=1\nfull avg10=0 avg60=0 avg300=0 total=0\n")
chk("CP5 read_cpu_psi fake file -> 65.2", ra.read_cpu_psi(T + "/cpu") == 65.2)
chk("CP6 read_cpu_psi missing -> None", ra.read_cpu_psi(T + "/nope") is None)
w(T + "/bad", "garbage\n")
chk("CP7 read_cpu_psi no some line -> None", ra.read_cpu_psi(T + "/bad") is None)
fake(swin=0, full=0.0)
r = ra.shadow_tick(NOW + 20000, [("nobody-x", NOW - 999)], 3, dict(env5, state_path=T + "/s7.json", PSI_CPU=T + "/cpu"), cg)
chk("CP8 shadow_tick reads PSI_CPU: held cpu, logged", not r["allow"] and r["reason"].startswith("cpu:") and r["cpu_some300"] == 65.2, r)
print(f"passed {P}, failed {F}"); sys.exit(1 if F else 0)
PY
