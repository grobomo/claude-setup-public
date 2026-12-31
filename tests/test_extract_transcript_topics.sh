. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck shell=bash source=lib/hermetic-header.sh
# Test tools/extract-transcript-topics and its clock job (#4656).
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
X=tools/extract-transcript-topics
J=modules/clock/user-jobs.d/summarize-held-card-topics
fail=0
ok() { if [ "$1" = 0 ]; then echo "ok $2"; else echo "FAIL $2"; fail=1; fi; }
b() { printf '{"message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":%s}}]}}\n' "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")"; }
{
  b 'tools/doing "#100 Reading the code"'
  b 'tools/doing "#100 Writing /home/u/x token=abc"'
  b 'tools/delegate file dl-1b0bfe21 for #200'
  b 'tools/doing "#101 Opening the PR"'
  echo 'not json'
} > "$D/t.jsonl"
S=$D/s.json
out=$($X --state "$S" "$D/t.jsonl"); ok $? "extract exit 0"
echo "$out" | grep -q '^Doing: #101 Opening the PR' ; ok $? "doing line"
echo "$out" | grep -q '^Done: #100' ; ok $? "done line"
echo "$out" | grep -q '^Filed: dl-1b0bfe21' ; ok $? "filed key"
if echo "$out" | grep -q '/home\|token'; then ok 1 "no path or secret"; else ok 0 "no path or secret"; fi
n=$(echo "$out" | wc -l); if [ "$n" -le 8 ]; then ok 0 "max 8 lines"; else ok 1 "max 8 lines"; fi
$X --state "$S" --commit "$D/t.jsonl" >/dev/null
$X --state "$S" "$D/t.jsonl" >/dev/null; rc=$?; if [ "$rc" = 3 ]; then ok 0 "nothing new: exit 3"; else ok 1 "nothing new: exit 3"; fi
b 'tools/doing "#102 Testing"' >> "$D/t.jsonl"
$X --state "$S" "$D/t.jsonl" | grep -q '#102'; ok $? "only new lines"
gzip -k "$D/t.jsonl"
$X --state "$D/s2.json" "$D/t.jsonl.gz" | grep -q '#102'; ok $? "gz read"
# job: posts once, then not again
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "$1|$2" >> "$POSTS"' > "$D/post"; chmod +x "$D/post"; export POSTS="$D/posts"
TRANSCRIPTS="$D/t.jsonl" STATE="$D/js.json" POST_CMD="$D/post" bash $J
TRANSCRIPTS="$D/t.jsonl" STATE="$D/js.json" POST_CMD="$D/post" bash $J
n=$(grep -c '^102|' "$D/posts"); test "$n" = 1; ok $? "job posts once on card 102"
exit $fail
