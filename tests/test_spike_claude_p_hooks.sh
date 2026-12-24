#!/bin/bash
# Tests for tools/spike-claude-p-hooks (#2716) with a stub claude on
# PATH: the stub runs the hook commands of the events in STUB_EVENTS
# from the --settings file, so no real claude call is made.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=${SPIKE:-$D/tools/spike-claude-p-hooks}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

mkdir -p "$T/bin"
cat >"$T/bin/claude" <<'STUB'
#!/bin/bash
[ "$1" = --version ] && { echo "9.9.9 (stub)"; exit 0; }
echo "$*" >>"$STUB_ARGS"
while [ $# -gt 0 ]; do
  [ "$1" = --settings ] && f=$2
  shift
done
for e in $STUB_EVENTS; do
  cmd=$(python3 -I -c 'import json,sys
print(json.load(open(sys.argv[1]))["hooks"][sys.argv[2]][0]["hooks"][0]["command"])' "$f" "$e")
  sh -c "$cmd"
done
echo ok
STUB
chmod +x "$T/bin/claude"
export STUB_ARGS=$T/args

run() { STUB_EVENTS=$1 PATH="$T/bin:$PATH" "$S" 2>&1; }

o=$(run "SessionStart Stop")
t "version line" '[[ $o == *"claude: 9.9.9 (stub)"* ]]'
t "date line" '[[ $o =~ date:\ [0-9]{4}-[0-9]{2}-[0-9]{2} ]]'
t "SessionStart fired" '[[ $o == *"SessionStart: fired"* ]]'
t "Stop fired" '[[ $o == *"Stop: fired"* ]]'
t "PreToolUse not fired" '[[ $o == *"PreToolUse: not fired"* ]]'
t "UserPromptSubmit not fired" \
  '[[ $o == *"UserPromptSubmit: not fired"* ]]'
t "PostToolUse not fired" '[[ $o == *"PostToolUse: not fired"* ]]'

o=$(run "SessionStart UserPromptSubmit PreToolUse PostToolUse Stop")
t "all five fired" '[ "$(grep -c ": fired$" <<<"$o")" = 5 ]'

o=$(run "")
t "none fired" '[ "$(grep -c ": not fired$" <<<"$o")" = 5 ]'

a=$(tail -1 "$STUB_ARGS")
t "uses -p" '[[ $a == "-p "* ]]'
t "skips user settings" '[[ $a == *"--setting-sources local"* ]]'
sf=$(sed -n "s/.*--settings \([^ ]*\) .*/\1/p" <<<"$a")
t "settings path seen" '[[ $sf == */settings.json ]]'
t "temp dir removed" '[ ! -e "$sf" ]'

exit $fail
