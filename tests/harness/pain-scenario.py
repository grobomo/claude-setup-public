#!/usr/bin/env python3
"""pain-scenario (#1911): one RCA pain scenario. usage: pain-scenario.py SCENARIO_DIR
env: HUB_SOCK (set by run-scenario).

Raises the scenario's signal.json as pain, runs the real pain responder once
with harmless runbooks (each exits 0), then checks the case against
expect.json: kind, owner and runbook. expect.json is written by hand in
tests/pain/rca-signals.json, never read from the catalog, so a wrong catalog
row turns exactly the scenarios of that kind red.
"""
import json, os, shutil, subprocess, sys, tempfile

here = os.path.dirname(os.path.realpath(__file__))
root = os.path.join(here, "..", "..")
sys.path.insert(0, here)
import hubclient  # noqa: E402
os.environ.setdefault("HUB_AGENT_TOKEN", "pain.responder")  # test hub token (#1992)

pain = os.environ.get("PAIN_MODULE_DIR") or os.path.join(root, "modules", "pain")  # a test points it at a mutated copy
scn, sock = sys.argv[1], os.environ["HUB_SOCK"]
signal = json.load(open(os.path.join(scn, "signal.json")))
want = json.load(open(os.path.join(scn, "expect.json")))
tmp = tempfile.mkdtemp()
try:
    rb = os.path.join(tmp, "runbooks")
    os.mkdir(rb)
    for name in os.listdir(os.path.join(pain, "runbooks")):
        with open(os.path.join(rb, name), "w") as f:
            f.write("#!/bin/sh\nexit 0\n")
        os.chmod(os.path.join(rb, name), 0o755)
    st, c = hubclient.call(sock, "POST", "/pain", signal, token="pain-raise")
    if st != 201:
        print("FAIL: pain refused: %s %s" % (st, c)); sys.exit(1)
    r = subprocess.run([sys.executable, "-I", os.path.join(pain, "responder.py"),
                        "--socket", sock, "--once"], capture_output=True, text=True, timeout=120,
                       env=dict(os.environ, PAIN_RUNBOOK_DIR=rb, PAIN_SPOOL_DIR=os.path.join(tmp, "spool")))
    if r.returncode:
        print("FAIL: responder rc %d: %s" % (r.returncode, r.stderr[-300:])); sys.exit(1)
    cases = hubclient.call(sock, "GET", "/cases", token="pain-raise")[1]["cases"]
    if len(cases) != 1:
        print("FAIL: %d cases, wanted 1" % len(cases)); sys.exit(1)
    got = {k: cases[0].get(k) for k in want}
    if got != want:
        print("FAIL: case %s, wanted %s" % (json.dumps(got), json.dumps(want))); sys.exit(1)
finally:
    shutil.rmtree(tmp, ignore_errors=True)
