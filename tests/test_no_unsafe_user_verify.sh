#!/usr/bin/env bash
# No script may run `systemd-analyze --user verify` against the
# live user bus (#360, lesson 41): it replaces
# /run/user/UID/systemd/private and `systemctl --user` stops
# working. Safe form: XDG_RUNTIME_DIR=DIR on the same line, DIR a
# trap-cleaned mktemp -d (an inline $(mktemp -d) leaks, #1016).
# The typed-command hook cannot see inside scripts; this can.
# Also flags `systemd-run --user` in test files (*/tests/*.sh): a
# test must not touch the live user bus (#363). A line is allowed if
# it has XDG_RUNTIME_DIR= or the opt-in ALLOW_LIVE_USER_BUS, or the
# file stubs systemd-run (bin/systemd-run).
# Usage: test_no_unsafe_user_verify.sh [ROOT]
set -u
root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
self=$(basename "$0")
a='systemd-analyze'
bad=$(grep -rnE --include='*.sh' "${a}[^;&|]*(--user[^;&|]*verify|verify[^;&|]*--user)" "$root" 2>/dev/null |
  grep -v "XDG_RUNTIME_DIR=" |
  grep -v "/$self:" |
  grep -v "test_block_user_systemd_verify.sh:" |
  grep -vE '^[^:]*:[0-9]+:[[:space:]]*#')
r='systemd-run'
bad_run=$(grep -rnE --include='*.sh' "${r}[^;&|]*--user" "$root" 2>/dev/null |
  grep -E '/tests/[^:]*:' |
  grep -v "XDG_RUNTIME_DIR=" |
  grep -v "ALLOW_LIVE_USER_BUS" |
  grep -v "/$self:" |
  grep -vE '^[^:]*:[0-9]+:[[:space:]]*#' |
  while IFS= read -r l; do
    # a test that puts a fake systemd-run on PATH is safe
    grep -q 'bin/systemd-run' "${l%%:*}" || echo "$l"
  done)
if [ -n "$bad_run" ]; then
  echo "FAIL: test uses systemd-run --user on the live bus:"
  echo "$bad_run"
  exit 1
fi
if [ -n "$bad" ]; then
  echo "FAIL: unguarded verify --user (use XDG_RUNTIME_DIR=\$T/xdg, T a trap-cleaned mktemp -d):"
  echo "$bad"
  exit 1
fi
echo "PASS: no unguarded systemd-analyze --user verify in *.sh, no live systemd-run --user in tests"
