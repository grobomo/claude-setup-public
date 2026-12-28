#!/bin/bash
# Console runner README must name every top-level file of the module,
# every file of its tests/ folder, and the prune clock job and the
# log-host fetch script (#3723, pin of #1199).
# Usage: bash tests/test_console_runner_readme.sh [README]
root=$(cd "$(dirname "$0")/.." && pwd)
mod=$root/modules/console-runner
readme=${1:-$mod/README.md}
[ -f "$readme" ] || { echo "FAIL: no README $readme"; exit 1; }
rc=0
for f in "$mod"/* "$mod"/tests/* "$root/modules/clock/jobs.d/console-runner-prune" \
         "$root/modules/vps-builder/fetch-received-log.sh"; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  if ! grep -qF -- "$b" "$readme"; then
    echo "FAIL: README does not mention $b"
    rc=1
  fi
done
[ $rc -eq 0 ] && echo "ok: README names all console-runner files"
exit $rc
