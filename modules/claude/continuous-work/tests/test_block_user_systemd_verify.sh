#!/bin/sh
# Tests block-user-systemd-verify.py: plain --user verify blocked (exit 2),
# verify with a scratch XDG_RUNTIME_DIR and everything else allowed.
# shellcheck disable=SC2016
H=$(cd "$(dirname "$0")/.." && pwd)/block-user-systemd-verify.py
fail=0
run() { # $1 = expected exit, $2 = command
  j=$(python3 -I -c 'import json,sys;print(json.dumps({"tool_input":{"command":sys.argv[1]}}))' "$2")
  printf '%s' "$j" | python3 -I "$H" 2>/dev/null; rc=$?
  if [ "$rc" = "$1" ]; then echo "ok   $1 <- $2"
  else echo "FAIL want $1 got $rc <- $2"; fail=1; fi
}
run 2 'systemd-analyze --user verify a.timer'
run 2 'cd x; systemd-analyze --user verify a.timer 2>&1 | head -3'
run 2 'systemd-analyze verify --user a.service'
run 2 'XDG_RUNTIME_DIR=/tmp/x true; systemd-analyze --user verify a.timer'
run 0 'XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze --user verify a.timer'
run 0 'systemd-analyze verify a.service'
run 0 'systemd-analyze --user calendar "*:00/15"'
run 0 'grep -n "systemd-analyze --user verify" wiki/lessons.md'
run 0 'XDG_RUNTIME_DIR="$(mktemp -d)" systemd-analyze --user verify a.timer'
run 0 'echo ok'
run 0 'D=$(mktemp -d); XDG_RUNTIME_DIR=$D systemd-analyze --user verify a.timer; rm -rf "$D"'
# the block message suggests the form that removes its folder (#1016)
j='{"tool_input":{"command":"systemd-analyze --user verify a.timer"}}'
m=$(printf '%s' "$j" | python3 -I "$H" 2>&1)
case $m in *'D=$(mktemp -d); XDG_RUNTIME_DIR=$D '*'rm -rf "$D"'*) echo "ok   message suggests a cleaned-up dir" ;;
  *) echo "FAIL message suggests a leaking form: $m"; fail=1 ;; esac
echo "---"; [ "$fail" = 0 ] && echo "all passed" || echo "FAILED"
[ "$fail" = 0 ]
