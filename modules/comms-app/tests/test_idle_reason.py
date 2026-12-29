#!/usr/bin/env python3
"""test_idle_reason.py: the app says why a worker is idle (#812).

Fake router-history.jsonl: each state, stale row, missing or bad
file, a huge file (tail read only), idle_text and now_why.
Run: python3 -I test_idle_reason.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, json, os, sys, tempfile, time


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


app.STATE = d = _tmp()
F = os.path.join(d, "router-history.jsonl")
now = time.time()


def row(age, **states):
    return json.dumps({"time": int(now - age),
                       "workers": {w: {"state": s} for w, s in states.items()}})


def put(*lines):
    with open(F, "w") as f:
        f.write("\n".join(lines) + "\n")


check("missing file -> {}", app.idle_reasons(now) == {})
put(row(60, claude2="no-cards", claude3="host-busy", claude4="busy"))
r = app.idle_reasons(now)
check("no-cards", r.get("claude2") == "no cards queued")
check("host-busy", r.get("claude3") == "waiting for RAM")
put(json.dumps({"time": int(now - 60), "workers": {
    "a": {"state": "host-busy", "why": "local busy: load high (9.0)"},
    "b": {"state": "host-busy", "why": "local busy: low on memory (200 MB available)"}}}))
r = app.idle_reasons(now)
check("host-busy by load says CPU, not RAM", r.get("a") == "waiting for CPU (load high)")
check("host-busy by memory says RAM", r.get("b") == "waiting for RAM")
put(row(60, claude2="no-cards", claude3="host-busy", claude4="busy"))
r = app.idle_reasons(now)
check("busy: no reason", "claude4" not in r)
put(row(900, a="busy"), row(60, claude2="no-cards"))
check("only the LAST row counts", app.idle_reasons(now) == {"claude2": "no cards queued"})
other = [json.dumps({"time": int(now - 5), "kind": "memory-pressure", "psi": 1}),
         json.dumps({"time": int(now - 2), "kind": "admission-shadow", "queued": 0})]
put(row(60, claude2="no-cards"), *other)
check("other row kinds after the workers row are skipped",
      app.idle_reasons(now) == {"claude2": "no cards queued"})
put(row(1200, claude2="no-cards"), *other)
check("quiet check uses the workers row time, not other kinds",
      app.idle_reasons(now).get("claude2", "").startswith("router quiet since "))
put(*other)
check("only other row kinds -> {}", app.idle_reasons(now) == {})
put(row(1200, claude2="no-cards"))
q = app.idle_reasons(now).get("claude2", "")
check("stale row -> router quiet since HH:MM", q.startswith("router quiet since ") and len(q) == 24)
put("not json", "[1,2]")
check("bad rows -> {}", app.idle_reasons(now) == {})
put('{"time": "x", "workers": 5}')
check("bad fields -> {}", app.idle_reasons(now) == {})
with open(F, "w") as f:  # ~30 MB of old rows, a good last row
    f.write((row(5000, claude2="host-busy") + "\n") * 300000)
    f.write(row(10, claude2="no-cards") + "\n")
t0 = time.time()
check("huge file: last row", app.idle_reasons(now) == {"claude2": "no cards queued"})
check("huge file: fast (tail read)", time.time() - t0 < 0.5)
with open(F, "w") as f:  # last row longer than the tail window is cut: no crash
    f.write(row(10, claude2="no-cards") + " " * (app.HIST_TAIL + 10) + "\n")
check("row cut by tail window -> {}", app.idle_reasons(now) == {})
b = {"name": "claude2", "task": "", "step": "", "idle": "13:12", "at": "13:12", "standby": False, "waits": 0}
check("idle_text without reason unchanged", app.idle_text(b) == "claude2: idle since 13:12")
b["why"] = "no cards queued"
check("idle_text with reason", app.idle_text(b) == "claude2: idle since 13:12 (no cards queued)")
b["waits"] = 7
check("reason before the review note", app.idle_text(b).endswith("(no cards queued); #7 waits for review"))
check("now_why idle carries the reason", app.now_why(5, "claude2", [b], {}) == "claude2: idle since 13:12 (no cards queued)")
print("failed", fails)
sys.exit(1 if fails else 0)
