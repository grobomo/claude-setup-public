#!/bin/bash
# #4689: wiki/rca/README.md names the two lines that close a user correction
# (user-corrections.py), and the template page shows both.
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for pat in '^    Correction: YYYY-MM-DD HH:MM CST' '^    Prevents: dl-' '^    Correction: 2026-12-31 15:13 CST' '^    Prevents: dl-dae51c90' 'Closing a user correction'; do
  if grep -q "$pat" "$R/wiki/rca/README.md"; then echo "ok   README has $pat"; else echo "FAIL README lacks $pat"; fail=1; fi
done
# the example page really closes the case
python3 -I - "$R" <<'PY' || fail=1
import sys, importlib.util
r = sys.argv[1]
s = importlib.util.spec_from_file_location("uc", r + "/modules/claude/continuous-work/user-corrections.py")
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
t = open(r + "/wiki/rca/0166-reddit-check-skipped.md").read()
assert m.closes(t, "2026-12-31 15:13 CST"), "page does not close the case"
print("ok   page 0166 closes the 15:13 case")
PY
exit $fail
