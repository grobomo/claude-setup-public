#!/bin/bash
# #1382: the 4 workflows that lacked a
# concurrency group cancel superseded runs
# (CI flood). Runs on main are never
# cancelled where the workflow runs on push.
cd "$(dirname "$0")/.." || exit 1
pass=0; fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $*"; }
NM="\${{ github.ref != 'refs/heads/main' }}"
chk() { # file want-cancel
  if python3 -I - "$1" "$2" <<'PY'
import sys, yaml
f, want = sys.argv[1:]
d = yaml.safe_load(open(f))
c = d.get("concurrency") or {}
n = f.split("/")[-1][:-4]
g = "%s-${{ github.ref }}" % n
v = c.get("cancel-in-progress")
if want == "true":
    want = True
sys.exit(0 if c.get("group") == g and v == want else 1)
PY
  then ok; else bad "$1"; fi
}
D=.github/workflows
chk $D/quickstart-ci.yml true
for w in check-wiki take-screenshots \
  scan-private-data; do
  chk $D/$w.yml "$NM"
done
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
