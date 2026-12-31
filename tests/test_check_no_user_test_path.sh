#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for tools/check-no-user-test-path (#4464): a fixture tree
# with a new user-test path fails; allowlisted it passes; tests/
# and *.md are skipped; the real tree passes.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
L=${LINT:-$D/tools/check-no-user-test-path}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
mkdir -p "$T/r/tools" "$T/r/modules/m/tests"
printf 'echo "How to test #1"\n' > "$T/r/tools/old"
printf 'tools/old #1 x\n' > "$T/r/tools/no-user-test-path.allow"
printf 'How to test\n' > "$T/r/modules/m/tests/t.sh"
printf 'How to test\n' > "$T/r/modules/m/README.md"
if out=$("$L" "$T/r"); then ok "known path passes"
else no "known path passes: $out"; fi
printf 'post("How to test")\n' > "$T/r/modules/m/new.py"
out=$("$L" "$T/r")
if [ $? = 1 ] && grep -q 'FAIL modules/m/new.py' <<<"$out"; then
  ok "new path fails"; else no "new path fails: $out"; fi
printf 'modules/m/new.py #2 y\n' >> "$T/r/tools/no-user-test-path.allow"
if out=$("$L" "$T/r"); then ok "allowlisted new path passes"
else no "allowlisted new path passes: $out"; fi
rm "$T/r/tools/old"
out=$("$L" "$T/r")
if grep -q 'note: tools/old no longer' <<<"$out"; then
  ok "stale entry noted"; else no "stale entry noted: $out"; fi
if out=$("$L"); then ok "real tree passes"
else no "real tree passes: $out"; fi
exit "$fail"
