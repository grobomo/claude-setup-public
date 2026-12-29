#!/usr/bin/env bash
# #3749: SIGTERM or SIGINT makes a survey or change run log
# "STOP: stopped by user", then "session closed", and exit 1 within 5 s,
# even while the page open is blocked (FAKE_CONSOLE_OPEN_BLOCK_S, read
# only by fake_console.py). A run with no signal ends as before.
# Usage: bash tests/test_console_session_stop.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, signal, subprocess, sys, time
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


RC = os.path.join(D, "tools", "render-consent")
consent = subprocess.run([RC, "no-billing"], capture_output=True,
                         text=True).stdout.strip().splitlines()[-1]
PROV = os.path.join(M, "providers", "fake-console.json")
HOST = "web1.example.test"
KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexample test"
kf = os.path.join(T, "key.pub")
open(kf, "w").write(KEY + "\n")


def survey_cmd(c, name):
    return [sys.executable, "-I", os.path.join(M, "run_survey.py"),
            "--driver", "fake", "--provider", PROV,
            "--profile", "no-billing", "--accepted", consent,
            "--server-id", "srv-1", "--ip", "203.0.113.10",
            "--hostname", HOST, "--base", c.base, "--render-consent", RC,
            "--sink-file", os.path.join(T, name + ".sink"),
            "--out", os.path.join(T, name)]


def acts(name):
    p = os.path.join(T, name, "actions.jsonl")
    return open(p).read().splitlines() if os.path.exists(p) else []


def run_signal(cmd, name, sig):
    """Start cmd with the page open blocked, signal it after 1 s."""
    os.environ["FAKE_CONSOLE_OPEN_BLOCK_S"] = "30"
    try:
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True)
        end = time.time() + 20
        while len(acts(name)) < 2 and time.time() < end:  # start lines
            time.sleep(0.05)
        time.sleep(1)
        t0 = time.time()
        p.send_signal(sig)
        try:
            p.wait(timeout=10)
        except subprocess.TimeoutExpired:
            p.kill(); p.wait()
        took = time.time() - t0
    finally:
        os.environ.pop("FAKE_CONSOLE_OPEN_BLOCK_S", None)
    lines = acts(name)
    a = [json.loads(x)["action"] for x in lines]
    lab = "%s %s" % (name, sig.name)
    t(lab + ": exit 1", p.returncode == 1, p.returncode)
    t(lab + ": exit within 5 s", took < 5, took)
    t(lab + ": ends STOP then session closed",
      a[-2:] == ["STOP: stopped by user", "session closed"], a)
    t(lab + ": chain verifies", bool(lines) and verify_chain(lines))
    return p


c = FakeConsole()
try:
    run_signal(survey_cmd(c, "sv1"), "sv1", signal.SIGTERM)
    run_signal(survey_cmd(c, "sv2"), "sv2", signal.SIGINT)

    # no signal: as before
    r = subprocess.run(survey_cmd(c, "plain"), capture_output=True,
                       text=True)
    a = [json.loads(x)["action"] for x in acts("plain")]
    t("no signal: exit 0, ends survey done, session closed",
      r.returncode == 0 and a[-2:] == ["survey done", "session closed"],
      (r.returncode, a))

    # change after a confirmed survey
    lastp = acts("plain")[-1]
    ok = "survey ok srv-1 " + json.loads(lastp)["hash"][:12]
    chg = [sys.executable, "-I", os.path.join(M, "run_change.py"),
           "--server-id", "srv-1", "--pubkey-file", kf]
    want = subprocess.run(chg + ["--print-line"], capture_output=True,
                          text=True).stdout.strip()
    cmd = chg + ["--driver", "fake", "--provider", PROV,
                 "--ip", "203.0.113.10", "--hostname", HOST,
                 "--base", c.base, "--survey", os.path.join(T, "plain"),
                 "--survey-ok", ok, "--approved", want,
                 "--sink-file", os.path.join(T, "ch1.sink"),
                 "--out", os.path.join(T, "ch1")]
    run_signal(cmd, "ch1", signal.SIGTERM)
    t("change signalled: nothing clicked or typed",
      c.clicks == [] and c.typed == [], (c.clicks, c.typed))
finally:
    c.close()
sys.exit(1 if fails else 0)
PY
