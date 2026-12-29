# shellcheck shell=bash
# Hermetic header (#4089, RCA 0040 F5). First line of a test:
#   . "$(dirname "$0")/lib/hermetic-header.sh"
# Run by hand (`bash tests/X.sh`), the test re-runs itself through
# `tools/run-local-tests --test`, so it gets a temp HOME and XDG dirs
# and never the real gh login. Inside the runner
# (RUN_LOCAL_TESTS_SANDBOX=1) it does nothing. Test arguments are
# not passed on: a sandboxed run takes none.
if [ "${RUN_LOCAL_TESTS_SANDBOX:-}" != 1 ]; then
  _hh_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
  exec python3 "$_hh_root/tools/run-local-tests" --test "$0"
fi
