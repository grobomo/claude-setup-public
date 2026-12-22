#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/allowlist.d/*.txt (#2172): approval-queue reads them too;
# a symlink there is refused; a step in no file is refused; the dir is
# protected like allowlist.txt.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/repo; mkdir -p "$R/wiki/queue/allowlist.d"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; echo "  out: ${out:-}"; fails=$((fails+1)); fi; }
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
printf '# base\n/opt/base-tool\n' > "$R/wiki/queue/allowlist.txt"
printf '/opt/d-tool\n' > "$R/wiki/queue/allowlist.d/7.txt"
printf '/opt/ignored-tool\n' > "$R/wiki/queue/allowlist.d/notes.md"
printf '# T\n/opt/base-tool a\n' > "$R/wiki/queue/1.steps"
printf '# T\n/opt/d-tool a\n' > "$R/wiki/queue/2.steps"
printf '# T\n/opt/nowhere a\n' > "$R/wiki/queue/3.steps"
printf '# T\n/opt/ignored-tool a\n' > "$R/wiki/queue/4.steps"
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
export APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/plans STATE_DIR=$T/state
export REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board
export SECRETARY_CMD=$T/sec GH=$T/gh REPO=OWNER/NAME
Q=$D/tools/approval-queue
out=$($Q plan 1 2>&1); ok "entry in allowlist.txt allowed" '[ $? = 0 ]'
out=$($Q plan 2 2>&1); ok "entry only in allowlist.d allowed" '[ $? = 0 ]'
out=$($Q plan 3 2>&1); ok "step in no file refused" '[ $? != 0 ] && [[ $out == *"not on the allowlist"* ]]'
out=$($Q plan 4 2>&1); ok "non-.txt file in allowlist.d ignored" '[ $? != 0 ] && [[ $out == *"not on the allowlist"* ]]'
ln -s ../../../../etc/passwd "$R/wiki/queue/allowlist.d/8.txt"
g add -A && g commit -qm link && g push -q origin HEAD:main && g fetch -q
out=$($Q plan 1 2>&1); ok "symlink in allowlist.d refused" '[ $? != 0 ] && [[ $out == *"not a regular file"* ]]'
# a bad file-prefix line names its real file (#2181)
g rm -q -f wiki/queue/allowlist.d/8.txt
printf 'file-prefix nope 0644\n' > "$R/wiki/queue/allowlist.d/x.txt"
g add -A && g commit -qm bad && g push -q origin HEAD:main && g fetch -q
out=$($Q plan 1 2>&1); ok "bad file-prefix names allowlist.d/x.txt" '[ $? != 0 ] && [[ $out == *"in wiki/queue/allowlist.d/x.txt:"* ]]'
# protected paths: every list naming allowlist.txt also covers allowlist.d
out=$(grep -n "^/wiki/queue/" "$D/.github/CODEOWNERS"); ok "CODEOWNERS covers wiki/queue/ (so allowlist.d)" '[ -n "$out" ]'
bad=""
for f in $(cd "$D" && git grep -lE "wiki/queue/allowlist\.txt" -- tools .github modules ':!tools/local-tests.d' ':!tools/approval-queue'); do
  grep -q "allowlist\.d" "$D/$f" || bad="$bad $f"
done
out="no allowlist.d next to allowlist.txt in:$bad"; ok "no tool/config names allowlist.txt without allowlist.d" '[ -z "$bad" ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
