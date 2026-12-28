#!/usr/bin/env python3
"""run_app_flow_cases.py BASE_URL OUT_DIR (#3854): the browser cases of
tests/test_run_app_flow.sh. BASE_URL is unused (it is the SHOTS_PY
signature of tools/check-comms-app-browser --run). Needs PW_CDP_URL."""
import atexit, json, os, shutil, subprocess, sys, tempfile
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FLOW = [
    {"name": "open a case", "do": "open"},
    {"name": "tap open case", "do": "tap", "selector": "#open"},
    {"name": "tap Summarize", "do": "tap", "selector": "#sum"},
    {"name": "read the summary", "do": "read", "selector": "#out", "contains": "Summary"},
]
if len(sys.argv) > 2:
    out = sys.argv[2]
else:
    out = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, out, True)
bad = 0


def case(name, page, want_rc, want_text, shots):
    global bad
    d = os.path.join(out, name)
    with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
        json.dump(FLOW, f); f.flush()
        r = subprocess.run([sys.executable, "-B", os.path.join(R, "tools", "run-app-flow"), f.name,
                            "file://" + os.path.realpath(os.path.join(R, "tests/fixtures/app-flow", page)), d],
                           capture_output=True, text=True)
    n = len([x for x in os.listdir(d) if x.endswith(".png")]) if os.path.isdir(d) else 0
    ok = r.returncode == want_rc and want_text in r.stdout and n == shots
    print(("PASS  " if ok else "FAIL  ") + name + "  rc=%s shots=%s\n%s" % (r.returncode, n, r.stdout if not ok else ""))
    bad += not ok


case("clipped-fails-at-Summarize", "clipped.html", 1, "FAIL step 3 tap Summarize: elementFromPoint", 3)
case("inview-passes", "inview.html", 0, "passed 4 steps", 4)
print("failed", bad)
sys.exit(1 if bad else 0)
