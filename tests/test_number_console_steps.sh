#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# number-console-steps (#1296): files 2 to 6 get card numbers and the
# roles test still passes on the renamed set.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
git -C "$D" ls-files -z | (cd "$D" && xargs -0 cp --parents -t "$T") 2>/dev/null
cd "$T" && git init -q && git add -A
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
ok "bad number refused" '! tools/number-console-steps 1 2 3 4 x 2>/dev/null'
ok "wrong count refused" '! tools/number-console-steps 1 2 2>/dev/null'
# a literal NNNN.steps is barred here (#2214), so name each file via $n
ok "renames" 'tools/number-console-steps 7002 7003 7004 7005 7006 >/dev/null && (for n in 7002 7003 7004 7005 7006; do [ -f "wiki/queue/$n.steps" ] || exit 1; done) && ! ls wiki/queue/dl-e1d9a3f2-[2-6].steps 2>/dev/null | grep -q .'
ok "how-to follows" 'grep -q 7004.steps wiki/howto/assisted-console-run.md && ! grep -q "dl-e1d9a3f2-4.steps" wiki/howto/assisted-console-run.md'
ok "roles test passes on the numbered set" 'bash tests/test_assisted_console_run_roles.sh >/dev/null 2>&1'
[ "$fails" = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
