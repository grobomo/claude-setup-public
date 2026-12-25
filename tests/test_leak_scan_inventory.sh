#!/usr/bin/env bash
# Test (#2914): an empty/foreign repo list is a scan error, not
# inventory findings; post_comment runs the repo's own secretary.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$D" <<'PY'
import atexit, importlib.util, os, shutil, subprocess, sys, tempfile
D = sys.argv[1]
spec = importlib.util.spec_from_file_location(
    "scan", D + "/modules/monitoring/leak-scan/scan-all-repos-for-leaks.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
fail = 0
def check(ok, msg):
    global fail
    print(("ok: " if ok else "FAIL: ") + msg); fail += not ok
inv = lambda: {"a", "b", "claude-comms"}
nomirror = lambda *a: "/nonexistent"
nohist = lambda *a: []
nodeny = lambda *a: []
kw = dict(mirror_fn=nomirror, hist_fn=nohist, deny_fn=nodeny, inv_fn=inv)
# (a) empty topic list: error, no 'no topic' lines
try:
    r = m.scan("o", "/tmp", "g", repos_fn=lambda o: [], **kw)
    check(False, "(a) empty list raised nothing: %r" % (r,))
except RuntimeError as e:
    check("none of the 3" in str(e), "(a) empty list is an error")
# (a2) through main: exit 2, nothing on stdout
out = tempfile.mkdtemp()
atexit.register(shutil.rmtree, out, True)
os.environ["CACHE"] = out
rc = m.main(["o"], scan_fn=lambda *a: m.scan(
    "o", out, "g", repos_fn=lambda o: [], **kw), modes_fn=lambda: [])
check(rc == 2, "(a2) main exits 2 (got %s)" % rc)
# (b) all repos listed: no inventory finding
r = m.scan("o", "/tmp", "g", repos_fn=lambda o: [
    ("a", True), ("b", True), ("claude-comms", False)], **kw)
check(r == [], "(b) full list: no findings %r" % (r,))
# (c) partial list still reports drift
r = m.scan("o", "/tmp", "g", repos_fn=lambda o: [("a", True)], **kw)
check(any("claude-comms: in projects.md but no topic" in x for x in r),
      "(c) partial list reports the missing repo")
# (d) post_comment with SECRETARY unset runs the repo's tools/secretary
seen = []
def fake_run(cmd, **k):
    seen.append(cmd[0])
    return subprocess.CompletedProcess(cmd, 0, "", "")
m.run = fake_run
os.environ.pop("SECRETARY", None); os.environ["COMMS_REPO"] = "x/y"
m.post_comment(1, "t")
want = os.path.realpath(D + "/tools/secretary")
check(seen and os.path.realpath(seen[0]) == want and os.path.isfile(want),
      "(d) secretary by full path: %r" % seen)
sys.exit(1 if fail else 0)
PY
