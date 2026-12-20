#!/bin/bash
# Tests for tools/check-card-repo-audit (#1687). Fixture trees only.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
A=${AUDIT:-$D/tools/check-card-repo-audit}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mk() { rm -rf "$T/r"; mkdir -p "$T/r/tools"; : >"$T/r/tools/card-repo-audit.allowlist"; }
run() { ROOT=$T/r "$A" >"$T/out" 2>&1; }

mk; printf '#!/bin/bash\ngh issue view 5 -R "$REPO"\n' >"$T/r/tools/bad"
run; t "bare REPO var fails" '[ $? = 1 ] && grep -q "new offender: tools/bad" $T/out'
mk; printf '#!/bin/bash\ngh issue list -R acme/widgets\n' >"$T/r/tools/lit"
run; t "literal OWNER/REPO fails" 'grep -q "tools/lit" $T/out'
mk; printf '#!/bin/bash\nR=$(board_repo.py full_ref 5)\ngh issue view 5 -R "$R"\n' >"$T/r/tools/good"
run; t "board_repo user passes" '[ $? = 0 ]'
mk; printf '#!/bin/bash\n# gh issue view 5 -R a/b\necho hi\n' >"$T/r/tools/prose"
run; t "comment-only mention passes" '[ $? = 0 ]'
mk; printf '#!/bin/bash\ngh issue view 5 -R "$REPO"\n' >"$T/r/tools/old"
echo "tools/old: legacy" >"$T/r/tools/card-repo-audit.allowlist"
run; t "allowlisted offender passes" '[ $? = 0 ]'
mk; echo 'echo none' >"$T/r/tools/old"; echo "tools/old: legacy" >"$T/r/tools/card-repo-audit.allowlist"
run; t "stale allowlist line fails" '[ $? = 1 ] && grep -q "stale allowlist line: tools/old" $T/out'
"$A" >"$T/out" 2>&1; t "real tree is clean with seeded allowlist" '[ $? = 0 ]'
exit $fail
