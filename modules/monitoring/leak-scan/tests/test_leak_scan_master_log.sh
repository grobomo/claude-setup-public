#!/bin/bash
# Leak scan findings enter the master log as part leak (#2924):
# a planted finding -> one leak.finding level 2 (subject = repo),
# clean -> none, a failing scan -> leak.scan_error level 3, a
# missing or failing writer keeps the exit code. Fixtures only.
set -u
D=$(cd "$(dirname "$0")/../../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0 CACHE="$T/c"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
python3 -I - "$D" "$T" <<'PY'
import importlib.util, os, sys
D, T = sys.argv[1:]
spec = importlib.util.spec_from_file_location("scan",
    D + "/modules/monitoring/leak-scan/scan-all-repos-for-leaks.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
L = T + "/ml/master.jsonl"
fail = 0
def check(ok, msg):
    global fail
    print(("ok   " if ok else "FAIL ") + msg); fail += not ok
def lines(kind):
    if not os.path.exists(L):
        return []
    return [x for x in open(L) if '"kind":"%s"' % kind in x]
def scan(hist):
    return lambda *a: m.scan("o", T, "g",
        repos_fn=lambda o: [("repo-a", True)],
        mirror_fn=lambda *a: "/nonexistent", hist_fn=lambda *a: hist,
        deny_fn=lambda *a: [], inv_fn=lambda: {"repo-a"})
run = lambda s: m.main(["o"], scan_fn=s, modes_fn=lambda: [])
check(run(scan([])) == 0 and lines("leak.finding") == [],
      "clean scan: exit 0, no leak line")
rc = run(scan(["f.txt:3 generic-api-key abc123"]))
f = lines("leak.finding")
check(rc == 1, "planted finding: exit 1 (got %s)" % rc)
check(len(f) == 1 and '"level":2' in f[0] and '"part":"leak"' in f[0]
      and '"subject":"repo-a"' in f[0], "one leak.finding, level 2, "
      "subject repo-a: %r" % f)
def boom(*a):  # #2914: the real empty-repo-list error
    return m.scan("o", T, "g", repos_fn=lambda o: [],
                  inv_fn=lambda: {"repo-a"})
rc = run(boom)
e = lines("leak.scan_error")
check(rc == 2 and len(e) == 1 and '"level":3' in e[0],
      "failing scan: exit 2, one leak.scan_error level 3: %r" % e)
for w in (T + "/missing", T + "/bad"):
    os.environ["MASTER_LOG_CMD"] = w
    check(run(scan(["g.txt:1 aws-key x"])) == 1 and run(boom) == 2,
          os.path.basename(w) + " writer: exit codes unchanged")
sys.exit(1 if fail else 0)
PY
