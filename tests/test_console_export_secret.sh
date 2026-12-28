#!/usr/bin/env bash
# #3696 (pin of #1199): a session with a typed fake password and a fake
# token, plus stray files (a `cred` file holding the password, an
# unnamed shots/9999.txt), is packed by export_session.py into an archive
# of exactly actions.jsonl, SHA256SUMS and the shots the log names; no
# member holds either secret; last stdout line starts with `export ok `.
# A session with no stray files gives the same member list.
# Usage: bash tests/test_console_export_secret.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/modules/console-runner" "$T" <<'PY'
import json, os, re, subprocess, sys, tarfile
M, T = sys.argv[1], sys.argv[2]
sys.path.insert(0, M)
from console_runner import AuditLog, Runner
from fake_console import FakeConsole, FakeDriver
PW, TOK = "Hunter2-fake-pw", "tok_FAKE_9f8e7d"
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


TARGET = {"server_id": "srv-1", "ip": "203.0.113.10",
          "hostname": "web1.example.test"}


def session(name, stray):
    s = os.path.join(T, name)
    c = FakeConsole()
    try:
        log = AuditLog(s, lambda line: None, [PW, TOK])
        r = Runner(FakeDriver(c.base), log, TARGET,
                   [re.escape(c.base) + "/servers/srv-1"], ["Delete server"])
        r.open(c.base + "/servers/srv-1")
        r.type_into("password", PW, "ref1")
        r.type_into("token", TOK, "ref1")
        r.click("Reboot", "ref2")
    finally:
        c.close()
    if stray:
        with open(os.path.join(s, "cred"), "w") as f:
            f.write(PW)
        with open(os.path.join(s, "shots", "9999.txt"), "w") as f:
            f.write("unnamed shot " + TOK)
    return s


def export(s, out):
    return subprocess.run(
        [sys.executable, "-I", os.path.join(M, "export_session.py"),
         "--session", s, "--out", out], capture_output=True, text=True)


def check(name, stray):
    s = session(name, stray)
    out = os.path.join(T, name + ".tgz")
    r = export(s, out)
    t(name + ": exit 0", r.returncode == 0, (r.returncode, r.stderr))
    last = r.stdout.splitlines()[-1] if r.stdout else ""
    t(name + ": last line starts with export ok ",
      last.startswith("export ok "), last)
    logs = open(os.path.join(s, "actions.jsonl")).read().splitlines()
    want = {"actions.jsonl", "SHA256SUMS"} | {json.loads(x)["shot"]
                                               for x in logs}
    t(name + ": session holds the typed values' log lines", len(logs) >= 4,
      len(logs))
    with tarfile.open(out, "r:gz") as tf:
        names = tf.getnames()
        blobs = {m.name: tf.extractfile(m).read() for m in tf.getmembers()}
    t(name + ": exactly log, named shots, SHA256SUMS",
      set(names) == want and len(names) == len(want), names)
    t(name + ": no password in any member",
      not any(PW.encode() in b for b in blobs.values()),
      [n for n, b in blobs.items() if PW.encode() in b])
    t(name + ": no token in any member",
      not any(TOK.encode() in b for b in blobs.values()),
      [n for n, b in blobs.items() if TOK.encode() in b])
    t(name + ": no cred file, no 9999 shot",
      "cred" not in names and "shots/9999.txt" not in names, names)
    return sorted(names)


a = check("stray", True)
b = check("clean", False)
t("same member list with and without stray files", a == b, (a, b))
print("failures: %d" % fails)
sys.exit(1 if fails else 0)
PY
