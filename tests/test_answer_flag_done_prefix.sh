#!/bin/bash
# shellcheck disable=SC2015,SC2016
# Tests for #2253: answer-flag --done gates only the caller's
# REASON, not its own "done, no change:" / "Answer to your FLAG:"
# prefixes. A fake check-claims hook records the judged text and
# refuses the prefix or an unbacked "fixed" line.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/tmp"; export TMPDIR=$T/tmp
L=$T/log; J=$T/judged
printf '#!/bin/bash\necho "$*" >>%s\n' "$L" >"$T/sec"
printf '#!/bin/bash\necho "board $1" >>%s\n' "$L" >"$T/brd"
cat >"$T/hook" <<H2
#!/bin/bash
cat "\$1" >"$J"
grep -q 'done, no change' "\$1" && exit 1
grep -q 'Answer to your FLAG' "\$1" && exit 1
grep -q '^fixed' "\$1" && ! grep -q '^Evidence:' "\$1" && exit 1
exit 0
H2
chmod +x "$T/sec" "$T/brd" "$T/hook"
: >"$T/flags"; echo "1. open" >"$T/steps"
export REPO=own/board SECRETARY=$T/sec ROUTE_FLAGS=$T/flags
export BOARD_VERIFY_CMD=$T/brd CLAIM_GATE_HOOK=$T/hook
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
WHY=$(printf '> fixed in main\nEvidence: tools/answer-flag:1')
rm -f "$L"
if "$H/tools/answer-flag" 5 --done "$WHY" --test "$T/steps" \
   >/dev/null 2>&1; then ok "quoted lines + evidence pass"
else no "quoted lines + evidence refused"; fi
[ "$(cat "$J")" = "$WHY" ] && ok "gate judged only REASON" \
  || no "judged [$(cat "$J")]"
grep -q 'Answer to your FLAG: done, no change: > fixed' "$L" \
  && ok "posted reply keeps the prefix" || no "prefix lost"
rm -f "$L"
"$H/tools/answer-flag" 5 --done "fixed it" --test "$T/steps" \
  >/dev/null 2>&1 && no "unbacked claim passed" \
  || ok "unbacked claim in REASON fails"
[ ! -s "$L" ] && ok "refused: nothing posted" || no "posted"
exit $fail
