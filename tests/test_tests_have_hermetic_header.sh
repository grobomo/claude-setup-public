#!/bin/bash
# #4089 (RCA 0040 F5): one-test hermetic runs.
# 1. run-local-tests --test runs a headed test with HOME in a temp dir.
# 2. A headed test run by hand re-runs itself in that sandbox.
# 3. Every tests/*.sh has the header, or is on the allow-list; the
#    list may only shrink (no stale or missing names).
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
H="$R/tests/lib/hermetic-header.sh"
printf '. %q\necho "$HOME" > "$OUT"\n' "$H" > "$T/fx.sh"
real=${RUN_LOCAL_TESTS_REAL_HOME_DIR:-$HOME}

# 1: --test mode
env -u RUN_LOCAL_TESTS_SANDBOX OUT="$T/h1" \
  python3 "$R/tools/run-local-tests" --test "$T/fx.sh" > "$T/o1" 2>&1
h=$(cat "$T/h1" 2>/dev/null)
case "$h" in
  */rlt-home-*) [ "$h" != "$real" ] && ok "--test: temp HOME $h" \
    || bad "--test: real HOME" ;;
  *) bad "--test: HOME='$h': $(tail -3 "$T/o1")" ;;
esac

# 2: by hand, the header re-runs through the runner
env -u RUN_LOCAL_TESTS_SANDBOX OUT="$T/h2" bash "$T/fx.sh" \
  > "$T/o2" 2>&1
case "$(cat "$T/h2" 2>/dev/null)" in
  */rlt-home-*) ok "by hand: sandboxed" ;;
  *) bad "by hand: not sandboxed: $(tail -3 "$T/o2")" ;;
esac
grep -q '^ok ' "$T/o2" || bad "by hand: no runner ok line"

# 3: header or allow-list. check DIR LIST prints FAIL lines.
check() {
  local d=$1 a=$2 line name f
  while IFS= read -r line; do
    name=${line##*/}
    if [ ! -f "$d/$name" ]; then
      echo "FAIL allow-list: $name is gone: drop the line"
    elif grep -q 'lib/hermetic-header\.sh' "$d/$name"; then
      echo "FAIL allow-list: $name has the header: drop the line"
    fi
  done < <(grep -v '^#' "$a" | grep .)
  for f in "$d"/*.sh; do
    name=${f##*/}
    grep -q 'lib/hermetic-header\.sh' "$f" && continue
    grep -qxF "tests/$name" "$a" && continue
    echo "FAIL $name: no hermetic header (tests/lib/hermetic-header.sh)"
  done
}
mkdir "$T/d"
echo 'echo new' > "$T/d/test_new.sh"
: > "$T/list"
check "$T/d" "$T/list" | grep -q 'test_new.sh: no hermetic' \
  && ok "a new test without the header fails" \
  || bad "a new test without the header passed"
echo tests/test_gone.sh > "$T/list"
check "$T/d" "$T/list" | grep -q 'test_gone.sh is gone' \
  && ok "a stale allow-list line fails" || bad "stale line passed"
out=$(check "$R/tests" "$R/tests/hermetic-header-allowlist.txt")
[ -z "$out" ] && ok "every test has the header or is listed" \
  || { echo "$out"; fail=1; }
exit "$fail"
