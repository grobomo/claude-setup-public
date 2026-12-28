#!/usr/bin/env bash
# #3654 (pin of #1199): after stop() the runner asks the console for
# the srv-1 page with the old session. Closed: last log line is
# "session closed", chain whole. Still open: "session still open",
# one stderr line naming srv-1, exit 2.
# Usage: bash tests/test_console_session_closed.sh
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


line = subprocess.run([os.path.join(D, "tools", "render-consent"),
                       "no-billing"], capture_output=True,
                      text=True).stdout.strip().splitlines()[-1]


def survey(name, c):
    d = os.path.join(T, name)
    sink = os.path.join(T, name + ".sink")
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "run_survey.py"),
         "--driver", "fake",
         "--provider", os.path.join(M, "providers", "fake-console.json"),
         "--profile", "no-billing", "--accepted", line,
         "--server-id", "srv-1", "--ip", "203.0.113.10",
         "--hostname", "web1.example.test", "--base", c.base,
         "--render-consent", os.path.join(D, "tools", "render-consent"),
         "--sink-file", sink, "--out", d], capture_output=True, text=True)
    lines = open(os.path.join(d, "actions.jsonl")).read().splitlines()
    return r, lines, sink


def check(name, lines, sink):
    rec = os.path.join(T, name + ".syslog")
    with open(rec, "w") as f:
        for ln in open(sink).read().splitlines():
            f.write("Dec 27 10:00:00 host console-runner: %s\n" % ln)
    r = subprocess.run([sys.executable, "-I",
                        os.path.join(M, "log_sender.py"), "check",
                        "--local", os.path.join(T, name, "actions.jsonl"),
                        "--received", rec], capture_output=True,
                       text=True)
    return r.returncode


try:
    c = FakeConsole()
    r, lines, sink = survey("closed", c)
    last = json.loads(lines[-1])["action"]
    t("closed: exit 0", r.returncode == 0, (r.returncode, r.stderr))
    t("closed: last line is 'session closed'", last == "session closed",
      last)
    t("closed: console refused the old session on the srv-1 page",
      c.refused == ["/servers/srv-1"], c.refused)
    t("closed: chain whole", verify_chain(lines))
    t("closed: log_sender check passes", check("closed", lines, sink) == 0)
    c.close()

    c = FakeConsole()
    c.keep_open_after_stop = True
    r, lines, sink = survey("open", c)
    last = json.loads(lines[-1])["action"]
    t("open: exit 2", r.returncode == 2, r.returncode)
    t("open: last line is 'session still open'",
      last == "session still open", last)
    err = r.stderr.strip().splitlines()
    t("open: one stderr line naming srv-1",
      len(err) == 1 and "srv-1" in err[0], err)
    t("open: console refused nothing", c.refused == [], c.refused)
    t("open: chain whole", verify_chain(lines))
    c.close()
finally:
    pass
print("%d failed" % fails)
sys.exit(1 if fails else 0)
PY
