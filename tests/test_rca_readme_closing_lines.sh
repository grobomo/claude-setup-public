#!/bin/bash
# #4689: wiki/rca/README.md names the two lines that close a user correction
# (user-corrections.py), and shows both in the template.
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for pat in '^    Correction: YYYY-MM-DD HH:MM CST' '^    Prevents: dl-' '^    Correction: 2026-12-31 15:13 CST' '^    Prevents: dl-dae51c90' 'Closing a user correction'; do
  if grep -q "$pat" "$R/wiki/rca/README.md"; then echo "ok   README has $pat"; else echo "FAIL README lacks $pat"; fail=1; fi
done
exit $fail
