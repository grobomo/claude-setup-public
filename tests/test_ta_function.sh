#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test the ta function with a fake tmux and tail on PATH (#3333).
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
for c in tmux tail; do
  printf '#!/bin/sh\necho "%s $*" >> "$CALLS"\n' "$c" > "$T/bin/$c"
  chmod +x "$T/bin/$c"
done
export CALLS="$T/calls" PATH="$T/bin:$PATH" TA_LOG_DIR="$T"
touch "$T/as-claude3.log"
. modules/claude/claude-user/templates/home/bashrc.d/new.sh
fail=0
chk() { # name expected-calls
  if [ "$(cat "$CALLS" 2>/dev/null)" = "$2" ]; then echo "ok $1"
  else echo "FAIL $1: got '$(cat "$CALLS" 2>/dev/null)'"; fail=1; fi
  rm -f "$CALLS"
}
ta; chk "ta" "tmux attach -t work"
ta 1; chk "ta 1" "tmux attach -t work"
ta 3 >/dev/null; chk "ta 3" "tail -f $T/as-claude3.log"
ta 5 2>/dev/null; rc=$?; chk "ta 5 (no log)" ""
[ $rc -eq 1 ] || { echo "FAIL ta 5 rc=$rc"; fail=1; }
ta x 2>/dev/null; rc=$?; chk "ta x" ""
[ $rc -eq 1 ] || { echo "FAIL ta x rc=$rc"; fail=1; }
exit $fail
