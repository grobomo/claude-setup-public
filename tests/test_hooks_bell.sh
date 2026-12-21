#!/bin/bash
# Tests for modules/hooks/bell.py and context-size.py (#1777): unit tests,
# scenario banner-bell, and two mutations (each must be CAUGHT):
# the bell printed on every call, and the context hook never firing.
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/hooks/test_bell.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
out=$(tests/harness/run-scenario banner-bell); rc=$?
echo "banner-bell: rc=$rc"
[ $rc = 77 ] || [ $rc = 0 ] || { echo "$out"; fails=$((fails + 1)); }
m() { # label file old new -- test cmd...
  local label=$1; shift
  out=$(tools/run-mutation "$@" 2>&1 | head -n 1)
  echo "mutation $label: $out"
  case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
m "bell every call (unit)" modules/hooks/bell.py 'if not parts:' 'if False:' -- python3 -I tests/hooks/test_bell.py
m "bell every call (scenario)" modules/hooks/bell.py 'if not parts:' 'if False:' -- tests/harness/run-scenario banner-bell
m "no seen file" modules/hooks/bell.py 'os.replace(tmp, seen_path)' 'pass' -- python3 -I tests/hooks/test_bell.py
m "context never fires" modules/hooks/context-size.py 'if n < limit:' 'if True:' -- python3 -I tests/hooks/test_bell.py
[ $fails = 0 ] && echo "ok: bell and context hook tests" || echo "FAIL: $fails"
exit $((fails > 0))
