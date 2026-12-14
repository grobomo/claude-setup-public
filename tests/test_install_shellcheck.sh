#!/usr/bin/env bash
# Tests for tools/install-shellcheck (#329), offline: a local file://
# mirror holds a FAKE tarball, so the checksum must refuse it. The good
# path (real download) is proven in CI by the step itself.
# Usage: bash tests/test_install_shellcheck.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
S=$SRC/tools/install-shellcheck
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
check() {
  if eval "$2"; then echo "PASS  $1"; pass=$((pass + 1))
  else echo "FAIL  $1"; fail=$((fail + 1)); fi
}
v=$(sed -n 's/^SC_VERSION=//p' "$S")
mkdir -p "$T/m/v$v" "$T/pkg/shellcheck-v$v"
printf '#!/bin/sh\necho "version: %s"\n' "$v" > "$T/pkg/shellcheck-v$v/shellcheck"
chmod +x "$T/pkg/shellcheck-v$v/shellcheck"
tar -cJf "$T/m/v$v/shellcheck-v$v.linux.x86_64.tar.xz" -C "$T/pkg" "shellcheck-v$v"

out=$("$S" 2>&1); rc=$?
check "I1 no DIR: usage, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *usage* ]]'
out=$(SC_URL_BASE=file://$T/m "$S" "$T/bin" 2>&1); rc=$?
check "I2 wrong checksum: exit 1, nothing installed" '[ $rc -eq 1 ] && [[ "$out" == *"sha256 mismatch"* ]] && [ ! -e "$T/bin/shellcheck" ]'
out=$(SC_URL_BASE=file://$T/none "$S" "$T/bin" 2>&1); rc=$?
check "I3 download fails: exit non-0, nothing installed" '[ $rc -ne 0 ] && [ ! -e "$T/bin/shellcheck" ]'
check "I4 pin is a plain version" '[[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]'
echo "---"
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
