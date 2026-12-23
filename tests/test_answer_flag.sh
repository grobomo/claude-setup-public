#!/bin/bash
# Tests for tools/answer-flag (#1532): a flagged card is handed
# back to the workers after the reply; a manager-own card and a
# FLAG USER card keep the manager label. Fake secretary and
# route-act record their calls; no network.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L=$T/log
mkdir "$T/tmp"; export TMPDIR=$T/tmp  # claim-gate leaves a folder (#2179)
cat >"$T/sec" <<S2
#!/bin/bash
a="\$*"; echo "\${a/ --prefix / }" >>$L
S2
printf '#!/bin/bash\necho "act $*" >>%s\n' "$L" >"$T/act"
chmod +x "$T/sec" "$T/act"
cat >"$T/flags" <<'J'
{"card": 1529, "kind": "flag", "text": "x"}
{"card": 77, "kind": "user", "text": "y"}
not json
J
printf '#!/bin/bash\necho "board $*" >>%s\n' "$L" >"$T/brd"
chmod +x "$T/brd"
export REPO=own/board SECRETARY=$T/sec ROUTE_ACT_CMD=$T/act ROUTE_FLAGS=$T/flags
export BOARD_VERIFY_CMD=$T/brd
# offline claim gate: fake hook, no model call
printf '#!/bin/bash\nexit 0\n' >"$T/hook"
chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
fail=0
check() { # NAME WANT
  got=$(cat "$L" 2>/dev/null); rm -f "$L"
  if [ "$got" = "$2" ]; then echo "ok: $1"
  else echo "FAIL: $1: got [$got] want [$2]"; fail=1; fi
}
"$H/tools/answer-flag" 1529 "go on" >/dev/null
check "flagged card -> reply then relabel" \
  "say own/board#1529 Answer to your FLAG: go on
act relabel 1529"
"$H/tools/answer-flag" 1600 "noted" >/dev/null
check "manager-own card keeps manager" "say own/board#1600 Answer to your FLAG: noted"
"$H/tools/answer-flag" 77 "asked" >/dev/null
check "FLAG USER card keeps manager" "say own/board#77 Answer to your FLAG: asked"
WHY=$(printf "met.\nEvidence: tools/answer-flag:1")
# #2179: --done: reply, then verify with the steps; no relabel
echo "1. open the card" >"$T/steps"
"$H/tools/answer-flag" 1529 --done "$WHY" --test "$T/steps" >/dev/null
check "--done -> reply, board verify, no relabel" \
  "say own/board#1529 Answer to your FLAG: done, no change: met.
Evidence: tools/answer-flag:1
board verify 1529 met.
Evidence: tools/answer-flag:1 --test $T/steps"
# gate refuses (exit 1): nothing posted, no board verify
printf '#!/bin/bash\nexit 1\n' >"$T/hook1"
chmod +x "$T/hook1"
# #2253: the gate judges only REASON, so it needs a claim word
WHY2=$(printf "fixed in main.\nEvidence: tools/answer-flag:1")
CLAIM_GATE_HOOK=$T/hook1 "$H/tools/answer-flag" 1529 \
  --done "$WHY2" --test "$T/steps" >/dev/null 2>&1
check "--done refused by gate -> nothing posted" ""
"$H/tools/answer-flag" 1529 --done "x" >/dev/null 2>&1
if [ $? -eq 2 ]; then echo "ok: --done without --test -> usage"
else echo "FAIL: --done without --test"; fail=1; fi
check "--done without --test posts nothing" ""
# every answer leaves an answer row; it does not change the kind
if [ "$(tail -n1 "$T/flags" | grep -c '"kind": "answer"')" = 1 ]
then echo "ok: answer row written"
else echo "FAIL: no answer row"; fail=1; fi
"$H/tools/answer-flag" 1529 "again" >/dev/null
check "newest row is an answer: flag kind still found" \
  "say own/board#1529 Answer to your FLAG: again
act relabel 1529"
printf '#!/bin/bash\nexit 1\n' >"$T/sec"
"$H/tools/answer-flag" 1529 "x" >/dev/null 2>&1
check "reply refused -> no relabel" ""
"$H/tools/answer-flag" abc x >/dev/null 2>&1
if [ $? -eq 2 ]; then echo "ok: bad card -> usage"
else echo "FAIL: bad card"; fail=1; fi
# #2209: no board repo -> refuse, post nothing
BOARD_CONFIG=$T/none REPO='' "$H/tools/answer-flag" 1867 "x" >/dev/null 2>&1
rc=$?
check "no board repo -> nothing posted" ""
if [ $rc -eq 2 ]; then echo "ok: no board repo -> exit 2"
else echo "FAIL: no board repo rc=$rc"; fail=1; fi
exit $fail
