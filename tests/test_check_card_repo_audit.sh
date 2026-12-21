#!/bin/bash
# Tests for tools/check-card-repo-audit (#1687). Fixture trees only.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
A=${AUDIT:-$D/tools/check-card-repo-audit}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mk() { rm -rf "$T/r"; mkdir -p "$T/r/tools" "$T/r/modules/m"; : >"$T/r/tools/card-repo-audit.allowlist"; : >"$T/r/tools/card-repo-audit-modules.allowlist"; }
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
M=$T/r/modules/m; ML=$T/r/tools/card-repo-audit-modules.allowlist
mk; printf '#!/bin/bash\ngh issue view 5 -R "$REPO"\n' >"$M/bad.sh"
run; t "module offender fails" '[ $? = 1 ] && grep -q "new offender: modules/m/bad.sh" $T/out'
echo "modules/m/bad.sh: B9b follow-up" >"$ML"
run; t "allowlisted module passes" '[ $? = 0 ]'
mk; echo 'echo none' >"$M/old.sh"; echo "modules/m/old.sh: x" >"$ML"
run; t "stale module line fails" '[ $? = 1 ] && grep -q "stale allowlist line: modules/m/old.sh" $T/out'
mk; echo "modules/m/x.sh: x" >"$T/r/tools/card-repo-audit.allowlist"; echo 'echo none' >"$M/x.sh"
run; t "module line in tools allowlist is stale" '[ $? = 1 ]'
mk; printf 'gh issue view 5 -R "$REPO"\n' >"$M/notes.md"
run; t "non-script module file ignored" '[ $? = 0 ]'
"$A" >"$T/out" 2>&1; t "real tree is clean with seeded allowlist" '[ $? = 0 ]'
exit $fail
