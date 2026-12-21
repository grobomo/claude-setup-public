#!/bin/bash
# #1492: every relative link in wiki/README.md points at a COMMITTED file
# (git ls-files, not the disk: a local untracked INDEX.md must not hide a 404 on GitHub).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
python3 -I - "$D" <<'P' || fail=1
import re, subprocess, sys, os
d = sys.argv[1]
tracked = set(subprocess.check_output(["git", "-C", d, "ls-files"], text=True).split("\n"))
text = open(os.path.join(d, "wiki/README.md"), encoding="utf-8").read()
bad = []
for m in re.finditer(r"\]\(([^)\s#]+)(?:#[^)]*)?\)", text):
    t = m.group(1)
    if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:", t):
        continue
    p = os.path.normpath(os.path.join("wiki", t))
    if p not in tracked and not any(f.startswith(p + "/") for f in tracked):
        bad.append(t)
for b in bad:
    print("FAIL wiki/README.md links to a file git does not track:", b)
if not bad:
    print("ok   wiki/README.md links all resolve to committed files")
sys.exit(1 if bad else 0)
P
exit $fail
