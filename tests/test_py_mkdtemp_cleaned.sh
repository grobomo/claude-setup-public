#!/usr/bin/env bash
# A Python test that calls tempfile.mkdtemp() must also delete the
# folder (#1020; shell twin: test_mktemp_dirs_cleaned.sh, #1016).
# Rule, per test file (test_*.py or any .py under a tests/ folder):
# a code line with `mkdtemp(` needs, somewhere in the same file,
# `rmtree` or `addCleanup` (or use `TemporaryDirectory`, which has
# no mkdtemp call). Comments and docstring-free text do not count.
# Opt-out: a `keeps-tmp: REASON` comment on the mkdtemp line.
# Usage: test_py_mkdtemp_cleaned.sh [ROOT]  (default: this repo).
# It first checks its own fixtures, so a broken checker cannot pass.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
root=${1:-$here}

check() { # $1 = dir; prints one "FAIL file:line: why" per problem
python3 -I - "$1" <<'PY'
import os, re, sys
root = sys.argv[1]
MK = re.compile(r"^[^#\n]*\bmkdtemp\(")
OK = re.compile(r"^[^#\n]*\b(rmtree|addCleanup)\b", re.M)
for d, ds, fs in os.walk(root):
    ds[:] = [x for x in ds if x not in (".git", "node_modules")]
    for f in fs:
        p = os.path.join(d, f)
        rel = os.path.relpath(p, root)
        if not f.endswith(".py") or not (
                f.startswith("test_") or "/tests/" in "/" + rel):
            continue
        text = open(p, errors="replace").read()
        hits = [n for n, l in enumerate(text.split("\n"), 1)
                if MK.search(l) and "keeps-tmp:" not in l]
        if hits and not OK.search(text):
            print(f"FAIL {rel}:{hits[0]}: mkdtemp() but no rmtree/"
                  "addCleanup in the file (use _tmp() with atexit, "
                  "TemporaryDirectory, or addCleanup)")
PY
}

F=$(mktemp -d); trap 'rm -rf "$F"' EXIT
mkdir -p "$F/m/tests"
printf 'import tempfile\nd = tempfile.mkdtemp()\n' > "$F/m/tests/test_bad.py"
printf 'import tempfile, shutil\nd = tempfile.mkdtemp()\nshutil.rmtree(d)\n' > "$F/m/tests/test_rmtree.py"
printf 'import tempfile\nwith tempfile.TemporaryDirectory() as d:\n    pass\n' > "$F/m/tests/test_ctx.py"
printf 'import tempfile\nd = tempfile.mkdtemp()  # keeps-tmp: demo\n' > "$F/m/tests/test_keep.py"
printf 'import tempfile\n# tempfile.mkdtemp() old; rmtree later\n' > "$F/m/tests/test_comment.py"
printf 'import tempfile\nd = tempfile.mkdtemp()\n' > "$F/m/serve.py"
printf 'import tempfile\n# rmtree here is a comment\nd = tempfile.mkdtemp()\n' > "$F/m/tests/test_cmt_only.py"
out=$(check "$F")
got=$(echo "$out" | grep -c '^FAIL')
if [ "$got" != 2 ] || ! echo "$out" | grep -q "test_bad.py:2" \
   || ! echo "$out" | grep -q "test_cmt_only.py:3"; then
  echo "FAIL self-test: checker is broken:"; echo "$out"; exit 1
fi
echo "ok   self-test (2 bad fixtures caught, 5 good passed)"

out=$(check "$root")
if [ -n "$out" ]; then echo "$out"; exit 1; fi
echo "ok   no Python test leaks a mkdtemp folder"
