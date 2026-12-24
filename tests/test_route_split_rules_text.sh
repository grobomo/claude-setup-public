#!/usr/bin/env bash
# Checks SPLIT_RULES in tools/route-start keeps the two
# rules from #2533: no 38-column wrap for repo files, and
# a new part gets its README bullet (no 'do not edit').
set -u
cd "$(dirname "$0")/.." || exit 1
txt=$(python3 -I -c '
import importlib.machinery as m, sys
l = m.SourceFileLoader("rs", "tools/route-start")
import importlib.util as u
s = u.spec_from_loader("rs", l)
mod = u.module_from_spec(s)
l.exec_module(mod)
print(mod.SPLIT_RULES)') || { echo "FAIL: load"; exit 1; }
fail=0
chk() {
  if grep -qF -- "$1" <<<"$txt"; then
    echo "ok: $2"
  else
    echo "FAIL: $2"; fail=1
  fi
}
chk "Never ask a sub-task to wrap README prose" \
  "rule a: no 38-col wrap of repo files"
chk "adds that file's bullet to the README" \
  "rule b: new part gets README bullet"
chk "never write 'do not edit' for that README" \
  "rule b: no 'do not edit'"
chk "skip it and name that file or decision" \
  "rule c: skip a timer fold already done"
chk "adds the file modules/claude/continuous-work/retired-units.d/OLD with the line 'OLD RUNNER CARD'" \
  "rule d: timer fold adds its retired file"
chk "never write 'do not edit' for that folder" \
  "rule d: no 'do not edit' for retired-units.d"
chk "One file per unit, so two open PRs never edit the same file" \
  "rule d: one file per unit"
chk "adds its own tests/test_clock_job_NAME.sh with a tools/local-tests.d conf" \
  "rule d: own test and conf"
exit "$fail"
