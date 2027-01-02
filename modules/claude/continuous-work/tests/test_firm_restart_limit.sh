#!/bin/bash
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #5383: the firm restart limit follows the compact window.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got $2 want $3"; fail=1; fi; }
# lim ENV...: print firm_restart_limit() with a clean env plus ENV
lim() { env -i PATH="$PATH" HOME="$T" CLAUDE_SETTINGS="$T/s.json" "$@" \
  python3 -I -c 'import importlib.util as u,sys
s=u.spec_from_file_location("k",sys.argv[1]+"/keep-working-on-stop.py")
m=u.module_from_spec(s);s.loader.exec_module(m);print(m.firm_restart_limit())' "$D"; }
chk "window in env: 60%" "$(lim CLAUDE_CODE_AUTO_COMPACT_WINDOW=120000)" 72000
echo '{"env":{"CLAUDE_CODE_AUTO_COMPACT_WINDOW":"100000"}}' >"$T/s.json"
chk "window in settings.json" "$(lim)" 60000
chk "explicit limit wins" "$(lim FIRM_RESTART_TOKENS=5000)" 5000
chk "explicit 0 = off" "$(lim FIRM_RESTART_TOKENS=0)" 0
chk "non-numeric falls back" "$(lim FIRM_RESTART_TOKENS=abc)" "$(lim)"
echo '{}' >"$T/s.json"
chk "no window: old default" "$(lim)" 150000
exit $fail
