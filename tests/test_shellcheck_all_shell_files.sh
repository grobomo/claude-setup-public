#!/bin/bash
# Tests for tools/shellcheck-all-shell-files (#773) on a scratch git
# repo: which files it finds, the dialect it picks, and that a warning
# fails the run. Usage: bash tests/test_shellcheck_all_shell_files.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
S=$SRC/tools/shellcheck-all-shell-files
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
check() {
  if eval "$2"; then echo "PASS  $1"; pass=$((pass + 1))
  else echo "FAIL  $1"; fail=$((fail + 1)); fi
}
# The pinned shellcheck, installed at most once (CI runners differ).
pin=$(sed -n 's/^SC_VERSION=//p' "$SRC/tools/install-shellcheck")
SC=$(command -v shellcheck || true)
if [ -z "$SC" ] || ! "$SC" --version | grep -qx "version: $pin"; then
  "$SRC/tools/install-shellcheck" "$T/sc" >/dev/null || exit 1
  SC=$T/sc/shellcheck
fi
export SHELLCHECK=$SC

R=$T/repo
mkdir -p "$R/sub"
git -C "$R" init -q
printf '#!/bin/sh\necho a\n' > "$R/a.sh"
printf '#!/usr/bin/env bash\necho run\n' > "$R/sub/runme"
printf '#!/usr/bin/env python3\nprint(1)\n' > "$R/x.py"
printf 'Read me.\n' > "$R/README"
printf '#!/bin/bash\necho no\n' > "$R/tool.bash"
printf 'f() { echo lib; }\n' > "$R/lib.sh"
ln -s a.sh "$R/link.sh"
git -C "$R" add -A
printf '#!/bin/sh\necho u\n' > "$R/untracked.sh"

out=$(REPO=$R "$S" --list 2>&1); rc=$?
want=$(printf 'a.sh\nlib.sh\nsub/runme')
check "F1 lists *.sh and the no-extension bash script only" \
  '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | sort)" = "$want" ]'

out=$(REPO=$R "$S" 2>&1); rc=$?
check "F2 clean repo: exit 0, ok line" \
  '[ $rc -eq 0 ] && [[ "$out" == *"ok: "*"3 shell files"* ]]'

printf '#!/usr/bin/env bash\nREPO= x\n' > "$R/sub/runme"
out=$(REPO=$R "$S" 2>&1); rc=$?
check "F3 a warning (SC1007) fails the run" \
  '[ $rc -eq 1 ] && [[ "$out" == *SC1007* ]] && [[ "$out" == *FAIL* ]]'
printf '#!/usr/bin/env bash\necho run\n' > "$R/sub/runme"

printf 'f() { [[ -n $1 ]]; }\n' > "$R/lib.sh"
out=$(REPO=$R "$S" 2>&1); rc=$?
check "F4 no shebang, no directive: linted as sh (SC3010)" \
  '[ $rc -eq 1 ] && [[ "$out" == *SC3010* ]]'
printf '# shellcheck shell=bash\nf() { [[ -n $1 ]]; }\n' > "$R/lib.sh"
out=$(REPO=$R "$S" 2>&1); rc=$?
check "F5 a shell= directive is honoured (bash, clean)" '[ $rc -eq 0 ]'

out=$(REPO=$R "$S" --bogus 2>&1); rc=$?
check "F6 unknown option: exit 2 with usage" \
  '[ $rc -eq 2 ] && [[ "$out" == *--list* ]]'

echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
