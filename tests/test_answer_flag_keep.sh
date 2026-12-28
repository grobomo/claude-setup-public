#!/bin/bash
# Tests for answer-flag --keep (#3740): reply and answer row are
# posted, the manager label stays, no route-act call.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L=$T/log; : >"$L"
mkdir "$T/tmp"; export TMPDIR=$T/tmp
printf '#!/bin/bash\na="$*"; echo "${a/ --prefix / }" >>%s\n' "$L" >"$T/sec"
printf '#!/bin/bash\necho "act $*" >>%s\n' "$L" >"$T/act"
printf '#!/bin/bash\nexit 0\n' >"$T/hook"
chmod +x "$T/sec" "$T/act" "$T/hook"
export REPO=own/board SECRETARY=$T/sec ROUTE_ACT_CMD=$T/act
export CLAIM_GATE_HOOK=$T/hook BOARD_VERIFY_CMD=$T/act
export ROUTE_FLAGS=$T/flags
echo '{"card": 5, "kind": "flag", "text": "x"}' >"$T/flags"
fail=0
ok() { if [ "$2" = "$3" ]; then echo "ok: $1"
  else echo "FAIL: $1: got [$2] want [$3]"; fail=1; fi; }
out=$("$H/tools/answer-flag" 5 --keep "noted" 2>&1)
ok "keep: message" "$out" "answer-flag: #5 keeps manager (--keep)"
ok "keep: reply only" "$(cat "$L")" "say own/board#5 Answer to your FLAG: noted"
ok "keep: answer row" "$(grep -c '"answer"' "$T/flags")" 1
: >"$L"
"$H/tools/answer-flag" 5 --keep "again" >/dev/null 2>&1
ok "keep again: no relabel" "$(grep -c '^act' "$L")" 0
: >"$L"
"$H/tools/answer-flag" 5 "go" >/dev/null 2>&1
ok "no keep: relabel" "$(grep -c '^act relabel 5' "$L")" 1
: >"$L"; echo "1. x" >"$T/steps"
"$H/tools/answer-flag" 5 --keep --done "met. Evidence: tools/answer-flag:1" --test "$T/steps" >/dev/null 2>&1
ok "keep+done: exit 2" "$?" 2
ok "keep+done: nothing posted" "$(cat "$L")" ""
grep -q -- '--keep' "$H/tools/answer-flag" && ok "header names --keep" 1 1
exit $fail
