#!/usr/bin/env bash
# #3542: survey_summary.py prints target, pages opened and the
# `survey ok ID HASH12` line for a good survey session (run_survey.py on
# the fake console); exit 2 and no survey ok line for an edited log
# line, a log that does not end in "survey done", a wrong target or a
# missing log.
# Usage: bash tests/test_console_survey_summary.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, shutil, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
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
c = FakeConsole()
S = os.path.join(T, "s")
r = subprocess.run(
    [sys.executable, "-I", os.path.join(M, "run_survey.py"),
     "--driver", "fake",
     "--provider", os.path.join(M, "providers", "fake-console.json"),
     "--profile", "no-billing", "--accepted", line,
     "--server-id", "srv-1", "--ip", "203.0.113.10",
     "--hostname", "web1.example.test", "--base", c.base,
     "--render-consent", os.path.join(D, "tools", "render-consent"),
     "--sink-file", os.path.join(T, "sink"), "--out", S],
    capture_output=True, text=True)
t("survey setup exits 0", r.returncode == 0, r.stderr)


def summary(d, ip="203.0.113.10"):
    return subprocess.run(
        [sys.executable, "-I", os.path.join(M, "survey_summary.py"),
         "--survey", d, "--server-id", "srv-1", "--ip", ip,
         "--hostname", "web1.example.test"],
        capture_output=True, text=True)


def copy(name, edit):
    d = os.path.join(T, name)
    shutil.copytree(S, d)
    p = os.path.join(d, "actions.jsonl")
    ls = open(p).read().splitlines()
    ls = edit(ls)
    open(p, "w").write("\n".join(ls) + "\n")
    return d


try:
    last = json.loads(open(os.path.join(S, "actions.jsonl"))
                      .read().splitlines()[-1])["hash"]
    r = summary(S)
    out = r.stdout.splitlines()
    t("good: exit 0", r.returncode == 0, (r.returncode, r.stderr))
    t("good: target line", "target srv-1 203.0.113.10 web1.example.test"
      in out, out)
    t("good: one page opened", "pages opened 1" in out, out)
    t("good: last line is survey ok ID HASH12",
      bool(out) and out[-1] == "survey ok srv-1 " + last[:12], out)

    def edit_line(ls):
        rec = json.loads(ls[2])
        rec["url"] = "http://127.0.0.1:1/other"
        ls[2] = json.dumps(rec, sort_keys=True)
        return ls
    r = summary(copy("edited", edit_line))
    t("edited line: exit 2", r.returncode == 2, r.returncode)
    t("edited line: names the broken chain",
      "chain is broken" in r.stderr, r.stderr)
    t("edited line: no survey ok line", "survey ok" not in r.stdout, r.stdout)

    r = summary(copy("cut", lambda ls: ls[:-2]))
    t("last line not survey done: exit 2", r.returncode == 2,
      r.returncode)
    t("last line not survey done: says so", "survey done" in r.stderr
      and "survey ok" not in r.stdout, (r.stdout, r.stderr))

    r = summary(S, ip="198.51.100.9")
    t("wrong IP: exit 2, no ok line", r.returncode == 2
      and "survey ok" not in r.stdout, (r.returncode, r.stdout))

    r = summary(os.path.join(T, "nope"))
    t("missing log: exit 2", r.returncode == 2, r.returncode)
finally:
    c.close()
print("failures: %d" % fails)
sys.exit(1 if fails else 0)
PY
