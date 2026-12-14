#!/usr/bin/env bash
# No script may run `systemd-analyze --user verify` against the
# live user bus (#360, lesson 41): it replaces
# /run/user/UID/systemd/private and `systemctl --user` stops
# working. Safe form: XDG_RUNTIME_DIR=$(mktemp -d) on the same line.
# The typed-command hook cannot see inside scripts; this can.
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
if [ -n "$bad" ]; then
  echo "FAIL: unguarded verify --user (use XDG_RUNTIME_DIR=\$(mktemp -d)):"
  echo "$bad"
  exit 1
fi
echo "PASS: no unguarded systemd-analyze --user verify in *.sh"
