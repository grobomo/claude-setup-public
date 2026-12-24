#!/bin/bash
# Tests for tools/spike-claude-p-handoff (#2735) with a stub claude
# on PATH: the stub writes a transcript with STUB_TOKENS usage and
# runs the PostToolUse hook up to twice, stopping like claude does
# when the hook prints "continue": false. No real claude call. Also
# pins the howto's "Stated result:" to its pasted output.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=${SPIKE:-$D/tools/spike-claude-p-handoff}
H=${HOWTO:-$D/wiki/howto/claude-p-handoff-spike.md}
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
tr=$PWD/transcript.jsonl
[ "$STUB_TOKENS" = none ] && tr=$PWD/missing.jsonl || printf \
  '{"type":"assistant","message":{"usage":{"input_tokens":%s}}}\n' \
  "$STUB_TOKENS" >"$tr"
cmd=$(python3 -I -c 'import json,sys
print(json.load(open(sys.argv[1]))["hooks"]["PostToolUse"][0]["hooks"][0]["command"])' "$f")
why=completed
for _ in 1 2; do
  o=$(printf '{"hook_event_name":"PostToolUse","transcript_path":"%s"}' \
    "$tr" | sh -c "$cmd")
  [[ $o == *'"continue": false'* ]] && { why=hook_stopped; break; }
done
echo "{\"terminal_reason\":\"$why\"}"
STUB
chmod +x "$T/bin/claude"
export STUB_ARGS=$T/args

run() { STUB_TOKENS=$1 LIMIT=$2 PATH="$T/bin:$PATH" "$S" 2>&1; }

o=$(run 16319 1)
t "version line" '[[ $o == *"claude: 9.9.9 (stub)"* ]]'
t "limit line" '[[ $o == *"limit: 1"* ]]'
t "stop: reason" '[[ $o == *"terminal_reason: hook_stopped"* ]]'
t "stop: one call" '[[ $o == *"PostToolUse calls: 1"* ]]'
t "stop: tokens read" \
  '[[ $o == *"hook read context: yes (16319 tokens)"* ]]'
t "stop: result yes" '[[ $o == *"result: yes"* ]]'
stub_real=$(sed -n 's/^result: //p' <<<"$o")

o=$(run 16319 10000000)
t "under limit: no stop" '[[ $o == *"handoff stop: no"* ]]'
t "under limit: two calls" '[[ $o == *"PostToolUse calls: 2"* ]]'
t "under limit: partly" '[[ $o == *"result: partly"* ]]'

o=$(run 70000 70000)
t "at 70000: stops" '[[ $o == *"result: yes"* ]]'
o=$(run 69999 70000)
t "at 69999: no stop" '[[ $o == *"result: partly"* ]]'

o=$(run none 1)
t "no transcript: not read" '[[ $o == *"hook read context: no"* ]]'
t "no transcript: result no" '[[ $o == *"result: no"* ]]'

a=$(tail -1 "$STUB_ARGS")
t "uses -p" '[[ $a == "-p "* ]]'
t "skips user settings" '[[ $a == *"--setting-sources local"* ]]'
t "json output" '[[ $a == *"--output-format json"* ]]'
sf=$(sed -n "s/.*--settings \([^ ]*\) .*/\1/p" <<<"$a")
t "temp dir removed" '[ -n "$sf" ] && [ ! -e "$sf" ]'

# The howto's stated result must match its pasted output and what
# the script says for the recorded run (16319 tokens, limit 1).
stated=$(sed -n 's/^Stated result: //p' "$H")
pasted=$(sed -n 's/^result: //p' "$H")
t "howto states yes/no/partly" '[[ $stated =~ ^(yes|no|partly)$ ]]'
t "howto stated = pasted ($stated/$pasted)" \
  '[ -n "$stated" ] && [ "$stated" = "$pasted" ]'
t "howto stated = script ($stated/$stub_real)" \
  '[ "$stated" = "$stub_real" ]'
t "howto cites kept output" \
  'grep -q "kept-output/[0-9-]*-[A-Za-z0-9]*\.txt" "$H"'

exit $fail
