#!/usr/bin/env bash
# #3653: export_session.py packs a survey session (run_survey.py on the
# fake console) into a tar.gz with actions.jsonl, every named shot and a
# SHA256SUMS that sha256sum -c accepts; last stdout line is
# `export ok SHA256`. An edited log line, a symlink in the session and an
# existing --out each exit 2 with no new file. #3850: an --out inside
# the repo tree exits 2 ('inside the repo') and writes nothing.
# Usage: bash tests/test_console_export.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, shutil, subprocess, sys, tarfile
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


def export(sess, out):
    return subprocess.run(
        [sys.executable, "-I", os.path.join(M, "export_session.py"),
         "--session", sess, "--out", out], capture_output=True, text=True)


def listing(d):
    return sorted(os.listdir(d))


try:
    out = os.path.join(T, "good.tgz")
    r = export(S, out)
    t("good: exit 0", r.returncode == 0, (r.returncode, r.stderr))
    sha = subprocess.run(["sha256sum", out], capture_output=True,
                         text=True).stdout.split()[0]
    last = r.stdout.splitlines()[-1] if r.stdout else ""
    t("good: last line is export ok SHA256", last == "export ok " + sha,
      (last, sha))
    X = os.path.join(T, "x")
    os.mkdir(X)
    with tarfile.open(out, "r:gz") as tf:
        names = tf.getnames()
        tf.extractall(X, filter="data")
    logs = open(os.path.join(S, "actions.jsonl")).read().splitlines()
    want = {"actions.jsonl", "SHA256SUMS"} | {json.loads(x)["shot"]
                                               for x in logs}
    t("good: archive holds exactly log, shots, SHA256SUMS",
      set(names) == want and len(names) == len(want), names)
    t("good: more than one shot", len(want) > 3, want)
    r2 = subprocess.run(["sha256sum", "-c", "SHA256SUMS"], cwd=X,
                        capture_output=True, text=True)
    t("good: sha256sum -c accepts", r2.returncode == 0, r2.stdout)
    t("good: log identical",
      open(os.path.join(X, "actions.jsonl")).read()
      == open(os.path.join(S, "actions.jsonl")).read())
    out2 = os.path.join(T, "again.tgz")
    export(S, out2)
    t("good: same session, same bytes",
      open(out, "rb").read() == open(out2, "rb").read())

    def refuse(name, sess, o, text):
        before = listing(T)
        r = export(sess, o)
        t(name + ": exit 2", r.returncode == 2, (r.returncode, r.stderr))
        t(name + ": no export ok line", "export ok" not in r.stdout,
          r.stdout)
        t(name + ": says why", text in r.stderr, r.stderr)
        t(name + ": no new file", listing(T) == before,
          set(listing(T)) ^ set(before))

    E = os.path.join(T, "edited")
    shutil.copytree(S, E)
    p = os.path.join(E, "actions.jsonl")
    ls = open(p).read().splitlines()
    rec = json.loads(ls[2])
    rec["url"] = "http://127.0.0.1:1/other"
    ls[2] = json.dumps(rec, sort_keys=True)
    open(p, "w").write("\n".join(ls) + "\n")
    refuse("edited log", E, os.path.join(T, "e.tgz"), "chain is broken")

    L = os.path.join(T, "linked")
    shutil.copytree(S, L)
    os.symlink("/etc/hostname", os.path.join(L, "evil"))
    refuse("symlink", L, os.path.join(T, "l.tgz"), "symlink")

    L2 = os.path.join(T, "linked2")
    shutil.copytree(S, L2)
    sh = os.path.join(L2, "shots", sorted(os.listdir(os.path.join(
        L2, "shots")))[0])
    os.unlink(sh)
    os.symlink("/etc/hostname", sh)
    refuse("symlinked shot", L2, os.path.join(T, "l2.tgz"), "symlink")

    G = os.path.join(T, "gap")
    shutil.copytree(S, G)
    os.unlink(os.path.join(G, "shots", sorted(os.listdir(os.path.join(
        G, "shots")))[0]))
    refuse("missing shot", G, os.path.join(T, "g.tgz"), "shot")

    refuse("missing session", os.path.join(T, "nope"),
           os.path.join(T, "n.tgz"), "not a plain directory")

    ex = os.path.join(T, "exists.tgz")
    open(ex, "w").write("keep")
    refuse("existing out", S, ex, "already exists")
    t("existing out: content kept", open(ex).read() == "keep")
    dl = os.path.join(T, "dangling.tgz")
    os.symlink(os.path.join(T, "target-not-made"), dl)
    refuse("dangling symlink out", S, dl, "already exists")
    t("dangling symlink out: target not created",
      not os.path.exists(os.path.join(T, "target-not-made")))
    rp = os.path.join(D, "export-3850-%d.tgz" % os.getpid())
    r = export(S, rp)
    t("in repo: exit 2", r.returncode == 2, (r.returncode, r.stderr))
    t("in repo: says inside the repo", "inside the repo" in r.stderr,
      r.stderr)
    t("in repo: no file", not os.path.lexists(rp))
    if os.path.lexists(rp):
        os.unlink(rp)
    r = export(S, os.path.join(T, "outside.tgz"))
    t("outside repo: export ok", r.stdout.startswith("export ok"),
      (r.stdout, r.stderr))
finally:
    c.close()
print("failures: %d" % fails)
sys.exit(1 if fails else 0)
PY
