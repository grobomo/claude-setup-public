#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for --quote-chat in tools/delegate (#4142).
# Run: bash tests/test_delegate_quote_chat.sh [DELEGATE]
cd "$(dirname "$0")/.." || exit 1
X=${1:-tools/delegate}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s; mkdir -p "$STATE_DIR"
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
rows() { cat "$STATE_DIR/delegate.jsonl" 2>/dev/null | wc -l; }
AT='2026-12-29 15:43:25 CST'
python3 -c '
import json,sys
q="Always use my \u201cexact\u201d words \u2014 it\u2019s a rule \u2013 ok"
open(sys.argv[1],"w").write(json.dumps({"at":sys.argv[2],"q":q})+"\n")
' "$STATE_DIR/receptionist-chats.jsonl" "$AT"
"$X" --draft "Enforce the quote rule" --priority user 2>"$D/e"; rc=$?
t "user priority without quote rc 2 ($rc)" [ "$rc" = 2 ]
t "hint names --quote-chat" grep -q -- --quote-chat "$D/e"
t "nothing filed" [ "$(rows)" = 0 ]
"$X" --draft "Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes. Enforce the quote rule" --priority user --quote-chat "$AT" >/dev/null; rc=$?
t "quote-chat rc 0 ($rc)" [ "$rc" = 0 ]
T=$(python3 -c 'import json;print(json.loads(open("'"$STATE_DIR"'/delegate.jsonl").readline())["text"])')
W='The user (chat 2026-12-29 15:43:25 CST, verbatim): "Always use my "exact" words -- it'"'"'s a rule - ok"'
t "text has exact ASCII quote" [ "$T" = "Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes. Enforce the quote rule $W" ]
"$X" --draft "Do it" --quote-chat "1999-01-01 00:00:00 CST" 2>/dev/null; rc=$?
t "unknown turn rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft 'Follow "Always use my exact words" now' --priority user 2>/dev/null; rc=$?
t "span not in chat rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft 'Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes. Follow "words -- it'"'"'s a rule - ok" now' --priority user >/dev/null 2>&1; rc=$?
t "span matches ASCII-mapped chat rc 0 ($rc)" [ "$rc" = 0 ]
"$X" --draft 'Follow "words -- it'"'"'s a ru" now' --priority user 2>/dev/null; rc=$?
t "span under 20 chars rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft 'Follow this verbatim: "Always ... words" now' 2>/dev/null; rc=$?
t "ellipsis in verbatim quote rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft 'Follow "Always ... words" now' >/dev/null 2>&1; rc=$?
t "ellipsis without verbatim rc 0 ($rc)" [ "$rc" = 0 ]
exit $fail
