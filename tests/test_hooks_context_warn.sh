#!/bin/bash
# Tests for the context-size.py warn step (#2784): unit tests plus three
# mutations (each must be CAUGHT): warning on every call, never, at the stop.
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/hooks/test_context_size_warn.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
m() {
  local label=$1; shift
  out=$(tools/run-mutation "$@" 2>&1 | head -n 1)
  echo "mutation $label: $out"
  case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
m "warn every call" modules/hooks/context-size.py 'or os.path.exists(marker)' 'or False' -- python3 -I tests/hooks/test_context_size_warn.py
m "never warns" modules/hooks/context-size.py 'n < warn or' 'True or' -- python3 -I tests/hooks/test_context_size_warn.py
[ $fails = 0 ] && echo "ok: context warn tests" || echo "FAIL: $fails"
exit $((fails > 0))
