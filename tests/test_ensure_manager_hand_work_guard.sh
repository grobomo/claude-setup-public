#!/bin/bash
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4682: the drift check re-adds the hand-work guard to settings.json,
# and a "manager: changes" secretary say is then denied for a normal PR.
# S=path overrides the script (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/tools/ensure-manager-hand-work-guard}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
export CLAUDE_SETTINGS=$T/settings.json
echo '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"echo other"}]}]}}' >"$CLAUDE_SETTINGS"
chk "missing guard: count 0" '[ "$(grep -c deny-manager-hand-work "$CLAUDE_SETTINGS")" = 0 ]'
out=$("$S" 2>&1); rc=$?
chk "missing guard is re-installed" '[ $rc = 0 ] && echo "$out" | grep -q "^fixed"'
chk "settings.json now names the hook" '[ "$(grep -c deny-manager-hand-work "$CLAUDE_SETTINGS")" -ge 1 ]'
chk "other hooks are kept" 'grep -q "echo other" "$CLAUDE_SETTINGS"'
before=$(cat "$CLAUDE_SETTINGS")
out=$("$S" 2>&1); rc=$?
chk "second run is a no-op" '[ $rc = 0 ] && echo "$out" | grep -q "^ok" && [ "$before" = "$(cat "$CLAUDE_SETTINGS")" ]'
rm -f "$CLAUDE_SETTINGS"
"$S" >/dev/null 2>&1
chk "no settings.json: created with the guard" '[ "$(grep -c deny-manager-hand-work "$CLAUDE_SETTINGS")" -ge 1 ]'
echo ':' >"$T/noop.sh"; echo '{}' >"$CLAUDE_SETTINGS"
INSTALLER=$T/noop.sh "$S" >/dev/null 2>&1; rc=$?
chk "installer that does nothing: exit 1" '[ $rc = 1 ]'
# the hook installed above denies a changes say, allows a plain one
export CLAUDE_SETTINGS=$T/s2.json; echo '{}' >"$CLAUDE_SETTINGS"; "$S" >/dev/null
cmd=$(python3 -I -c 'import json,sys;print([h["command"] for e in json.load(open(sys.argv[1]))["hooks"]["PreToolUse"] for h in e["hooks"] if "deny-manager-hand-work" in h["command"]][0])' "$CLAUDE_SETTINGS")
j() { python3 -I -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":"/tmp","tool_input":{"command":sys.argv[1]}}))' "$1"; }
j "tools/secretary say '#4160' --body ' manager: changes at e62b4b0 '" | sh -c "$cmd" >/dev/null 2>&1; rc=$?
chk "installed hook denies a changes say (exit 2)" '[ $rc = 2 ]'
j "tools/secretary say '#4160' --body 'ok'" | sh -c "$cmd" >/dev/null 2>&1; rc=$?
chk "installed hook allows a plain say" '[ $rc = 0 ]'
echo "fail=$fail"; exit $fail
