#!/usr/bin/env bash
# #3454: run_survey.py runs one read-only survey session from a
# provider profile, on the fake console. Checks: the consent line,
# the hash chain, no click/type, target mismatch stop.
# Usage: bash tests/test_console_survey.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from console_runner import verify_chain
from fake_console import FakeConsole
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


out = subprocess.run([os.path.join(D, "tools", "render-consent"),
                      "no-billing"], capture_output=True, text=True)
line = out.stdout.strip().splitlines()[-1]
c = FakeConsole()


def survey(name, sid, ip, accepted=line):
    d = os.path.join(T, name)
    sink = os.path.join(T, name + ".sink")
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "run_survey.py"),
         "--driver", "fake",
         "--provider", os.path.join(M, "providers", "fake-console.json"),
         "--profile", "no-billing", "--accepted", accepted,
         "--server-id", sid, "--ip", ip,
         "--hostname", "web1.example.test", "--base", c.base,
         "--render-consent", os.path.join(D, "tools", "render-consent"),
         "--sink-file", sink, "--out", d], capture_output=True,
        text=True)
    p = os.path.join(d, "actions.jsonl")
    lines = open(p).read().splitlines() if os.path.exists(p) else None
    sl = open(sink).read().splitlines() if os.path.exists(sink) else None
    return r, lines, sl


VER = json.load(open(os.path.join(D, "wiki/legal/consent-profiles/no-billing.json")))["version"]
try:
    r, lines, sl = survey("ok", "srv-1", "203.0.113.10")
    t("good run exits 0", r.returncode == 0, (r.returncode, r.stderr))
    t("chain verifies", bool(lines) and verify_chain(lines))
    acts = [json.loads(x)["action"] for x in lines or []]
    t("first line names profile and version",
      bool(acts) and "no-billing" in acts[0] and "v" + VER in acts[0], acts)
    t("exactly one line holds the IP",
      sum("203.0.113.10" in a for a in acts) == 1, acts)
    t("no click or type line",
      not any(a.startswith(("click", "type")) for a in acts), acts)
    t("no click or type reached the console",
      c.clicks == [] and c.typed == [], (c.clicks, c.typed))
    t("sink copy holds every actions.jsonl line in order",
      bool(lines) and sl == lines, (sl, lines))
    t("sink copy passes verify_chain", bool(sl) and verify_chain(sl))

    r, lines, sl = survey("mm", "srv-2", "203.0.113.10")
    acts = [json.loads(x)["action"] for x in lines or []]
    t("wrong IP exits 1", r.returncode == 1, r.returncode)
    t("STOP line says target mismatch on ip",
      any(a.startswith("STOP") and "target mismatch on ip" in a
          for a in acts), acts)
    t("stopped chain still verifies", bool(lines) and verify_chain(lines))
    t("STOP line reaches the sink", bool(sl) and sl == lines and
      any("STOP" in json.loads(x)["action"] for x in sl), sl)

    r, lines, sl = survey("bad", "srv-1", "203.0.113.10",
                      accepted=line[:-1] + "0")
    t("wrong --accepted exits 2", r.returncode == 2, r.returncode)
    t("wrong --accepted writes no actions.jsonl", lines is None)
    t("wrong --accepted writes nothing to the sink", sl is None)
finally:
    c.close()
sys.exit(1 if fails else 0)
PY
