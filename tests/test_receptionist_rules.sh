#!/bin/bash
# Tests for tools/write-receptionist-rules (#3434).
# shellcheck disable=SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=${WRITER:-$D/tools/write-receptionist-rules}
S=$D/modules/comms-app/serve-comms-app.py
P=$D/wiki/howto/receptionist-rules.md
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

t "check passes on the repo" '"$W" --check >/dev/null'
sed 's/the receptionist for the user/the greeter for the user/' "$S" >"$T/s.py"
t "changed word is a real change" '! cmp -s "$S" "$T/s.py"'
t "check fails on one changed word" \
  '! "$W" --check --src "$T/s.py" >/dev/null'
t "check fails on a stale page" \
  'echo x >>"$T/p.md"; ! "$W" --check --out "$T/p.md" >/dev/null'
t "page has Read,Grep,Glob" 'grep -q "Read,Grep,Glob" "$P"'
t "page has max-turns and timeout" \
  'grep -q -- "--max-turns" "$P" && grep -q "timeout: .150. s" "$P"'
t "page has disallowedTools" 'grep -q -- "--disallowedTools: .mcp__" "$P"'
t "launch values marked enforced" \
  'grep -q "enforced by the launch command" "$P"'
t "prompt rules marked prompt only" 'grep -q "(prompt only)" "$P"'
t "page is ASCII" '! grep -qP "[^\x00-\x7f]" "$P"'
t "source unchanged by the tool" \
  '"$W" --out "$T/o.md" && git -C "$D" diff --quiet -- modules/comms-app/serve-comms-app.py'
exit $fail
