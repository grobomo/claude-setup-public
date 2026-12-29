#!/bin/bash
# #4038 (part of #1728): any file under tools/ runs the tools README
# test (conf maps the folder prefix), and that test fails for a new
# tools/ file with no README line.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
out=$(cd "$D" && tools/run-local-tests --list tools/x-new 2>&1)
printf '%s\n' "$out" | grep -qxF 'bash tests/test_tools_readme.sh' ||
  { echo "FAIL: tools/x-new does not run test_tools_readme.sh"; fail=1; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir "$T/tools" "$T/tests"
cp "$D/tools/README.md" "$T/tools/"
for p in "$D"/tools/*; do
  n=$(basename "$p")
  case $n in README.md|__pycache__) continue;; esac
  if [ -d "$p" ]; then mkdir "$T/tools/$n"; else : >"$T/tools/$n"; fi
done
ROOT=$T bash "$D/tests/test_tools_readme.sh" >/dev/null 2>&1 ||
  { echo "FAIL: baseline copy should pass"; fail=1; }
: >"$T/tools/x-new"
ROOT=$T bash "$D/tests/test_tools_readme.sh" >/dev/null 2>&1 &&
  { echo "FAIL: unlisted tools/x-new was not caught"; fail=1; }
[ $fail = 0 ] && echo "ok: tools/ prefix runs the README test"
exit $fail
