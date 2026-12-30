#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# A new tools/ file selects test_tools_readme.sh in the map, and
# that test fails when the file has no README line (#4213, part of
# #1728). The map is by the tools/ prefix, not a file list.
R=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
cd "$R" || exit 1
fail=0
sel=$(tools/run-local-tests --list tools/zz-new-fixture-tool 2>&1)
if printf '%s\n' "$sel" | grep -qxF 'bash tests/test_tools_readme.sh'; then
  echo "ok: new tools/ file selects test_tools_readme.sh"
else
  echo "FAIL: new tools/ file did not select test_tools_readme.sh"; fail=1
fi
# Fixture tree: copy of tools/README.md + test, one extra tools file.
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tools" "$T/tests"
cp tests/test_tools_readme.sh "$T/tests/"
for p in tools/*; do
  n=$(basename "$p"); [ -d "$p" ] && mkdir "$T/tools/$n" || : > "$T/tools/$n"
done
cp tools/README.md "$T/tools/README.md"
: > "$T/tools/zz-new-fixture-tool"
if ROOT=$T bash "$T/tests/test_tools_readme.sh" >/dev/null 2>&1; then
  echo "FAIL: readme test passed with an unlisted tools/ file"; fail=1
else
  echo "ok: readme test fails on an unlisted tools/ file"
fi
exit $fail
