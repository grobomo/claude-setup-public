#!/bin/bash
# #2341: guard: every tests/pain/test_*.py is named in some tools/local-tests.d/*.conf,
# so CI and the pre-push run really run it (part of #1728). A new test with no conf line
# is refused, naming the file. KNOWN_UNMAPPED lists files still waiting for their mapping
# card; remove a name when its conf lands (a name that IS mapped is refused as stale).
# Usage: test_pain_tests_mapped.sh [ROOT]   (ROOT = tree to scan, default the repo)
# Self-test (fixture tree with one extra unmapped test) runs when ROOT is not given.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)

KNOWN_UNMAPPED="
"

KNOWN_FLAT=$(printf %s "$KNOWN_UNMAPPED" | tr '\n' ' ')

scan() {  # scan ROOT: print a line per problem, return 1 if any
  local root=$1 f b bad=0 k c confs=""
  # #4083: read the lists once with builtins; a grep per test put a 100 KB argv in sudo.log each time
  for c in "$root"/tools/local-tests.d/*.conf; do [ -e "$c" ] && confs+=$(<"$c")$'\n'; done
  for f in "$root"/tests/pain/test_*.py; do
    [ -e "$f" ] || continue
    b=$(basename "$f")
    if [[ $confs == *"$b"* ]]; then
      for k in $KNOWN_UNMAPPED; do
        [ "$k" = "$b" ] && { echo "STALE: $b is mapped; remove it from KNOWN_UNMAPPED"; bad=1; }
      done
    else
      case " $KNOWN_FLAT " in
        *" $b "*) ;;
        *) echo "UNMAPPED: tests/pain/$b is named in no tools/local-tests.d/*.conf"; bad=1 ;;
      esac
    fi
  done
  return $bad
}

if [ $# -ge 1 ]; then scan "$1"; exit $?; fi

P=0; F=0
t() { if eval "$2"; then P=$((P+1)); echo "ok   $1"; else F=$((F+1)); echo "FAIL $1"; fi; }
out=$(scan "$HERE"); rc=$?
t "real tree passes" "[ $rc = 0 ]"
[ -n "$out" ] && echo "$out"

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tests/pain" "$T/tools/local-tests.d"
: >"$T/tests/pain/test_mapped.py"
printf 'tests/pain/\tpython3 -I tests/pain/test_mapped.py\n' >"$T/tools/local-tests.d/a.conf"
t "fixture all mapped passes" "bash '$0' '$T' >/dev/null"
: >"$T/tests/pain/test_extra_unmapped.py"
out=$(bash "$0" "$T"); rc=$?
t "fixture with extra unmapped test exits non-zero" "[ $rc != 0 ]"
t "output names the unmapped file" "echo '$out' | grep -q test_extra_unmapped.py"
: >"$T/tests/pain/_helper.py"; rm "$T/tests/pain/test_extra_unmapped.py"
t "non-test helper files are ignored" "bash '$0' '$T' >/dev/null"
echo "pass=$P fail=$F"
[ "$F" = 0 ]
