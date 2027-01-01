#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4778: the fix-worked check for idle causes.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
N=1800000000; M=$((N-5*3600))   # merged 5 h ago: after window over
cat >"$T/cards" <<'J'
[{"number":1,"status":"Verify"},{"number":2,"status":"Verify"},{"number":3,"status":"Verify"},{"number":4,"status":"Queued"},{"number":5,"status":"Verify"}]
J
printf '#!/bin/sh\ncat %s/cards\n' "$T" >"$T/cardscmd"
# PR: 1 bad fix, 2 good fix, 3 no cause in Plan, 5 cause named only outside the Plan
cat >"$T/pr" <<EOF2
#!/bin/sh
case \$1 in
 1|2) printf '%s\n' '{"mergedAt":$M,"body":"## Plan\\nFix p0-standby/none-startable.\\n## Design\\nx"}';;
 3) printf '%s\n' '{"mergedAt":$M,"body":"## Plan\\nNothing.\\n"}';;
 5) printf '%s\n' '{"mergedAt":$M,"body":"## Plan\\nx\\n## Design\\np0-standby/none-startable"}';;
esac
EOF2
# meter: MEASURE_NOW before merge -> 197; after -> per card file
cat >"$T/meter" <<EOF2
#!/bin/sh
if [ "\$MEASURE_NOW" -le $M ]; then v=\$(cat $T/before); else v=\$(cat $T/after); fi
printf '%s\n' '[{"worker":"a","causes":{"p0-standby/none-startable":'\$v'}},{"worker":"b","causes":{}}]'
EOF2
printf '#!/bin/sh\ncat >>%s/comments; echo "@@ $1" >>%s/comments\n' "$T" "$T" >"$T/comment"
printf '#!/bin/sh\necho "$@" >>%s/moves\n' "$T" >"$T/move"
chmod +x "$T"/*
# "sh FILE", not FILE: a temp dir mounted noexec (some CI hosts) cannot run a stub directly
export CIF_CARDS_CMD="sh $T/cardscmd" CIF_PR_CMD="sh $T/pr" CIF_MEASURE_CMD="sh $T/meter" \
  CIF_COMMENT_CMD="sh $T/comment" CIF_MOVE_CMD="sh $T/move" CIF_NOW=$N CIF_STATE=$T/state.json
run() { rm -f "$T/comments" "$T/moves" "$T/state.json"; echo "${BEFORE:-197}" >"$T/before"; echo "$1" >"$T/after"; python3 -I "$D/tools/check-idle-fix" "${@:2}" >"$T/out" 2>&1; }

run 197
[ -s "$T/out" ] && sed 's/^/  tool: /' "$T/out"
grep -q "197 in the 3 h before" "$T/comments" && grep -q "Back to Queued" "$T/comments" && ok "no fall: numbers posted" || no "no fall posted"
grep -q "^1 Queued" "$T/moves" && ok "card 1 back to Queued" || no "card 1 not moved"
[ "$(wc -l <"$T/moves")" = 2 ] && ok "only cards 1,2 judged (3,5 no Plan cause, 4 not Verify)" || no "judged wrong cards: $(cat $T/moves)"
run 98
[ ! -e "$T/moves" ] && grep -q "fix worked" "$T/comments" && ok "fell 197->98 (just under half minus 1? 98*2<=197): stays" || no "98 should pass"
BEFORE=196 run 98
[ ! -e "$T/moves" ] && ok "exactly half: stays" || no "exactly half should pass"
run 99
grep -q "^1 Queued" "$T/moves" && ok "99 is not half: back" || no "99 should go back"
run 0
[ ! -e "$T/moves" ] && ok "fell to 0: stays" || no "0 should pass"
# second run judges nothing again
python3 -I "$D/tools/check-idle-fix" >/dev/null 2>&1; [ "$(grep -c '@@' "$T/comments")" = 2 ] && ok "judged once" || no "judged twice"
# too early
rm -f "$T/state.json"; CIF_NOW=$((M+3*3600)) python3 -I "$D/tools/check-idle-fix" >"$T/out" 2>&1
[ "$(grep -c '@@' "$T/comments")" = 2 ] && ok "too early: nothing" || no "acted too early"
# unreadable meter: no comment, no move, not recorded
rm -f "$T/comments" "$T/moves" "$T/state.json"
printf '#!/bin/sh\nexit 1\n' >"$T/meter"
python3 -I "$D/tools/check-idle-fix" >"$T/out" 2>&1
grep -q unreadable "$T/out" && [ ! -e "$T/comments" ] && [ ! -e "$T/moves" ] && [ ! -e "$T/state.json" ] && ok "unreadable meter: no verdict" || no "unreadable meter judged"
exit $fail
