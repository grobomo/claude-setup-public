#!/bin/bash
# #3367: a post refused by the claim gate gets one revise call and
# one more post; the drafts stay in the state dir.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
cat > "$T/cards.json" <<'J'
[{"number":1728,"state":"OPEN","status":"Now","labels":["P0"],"title":"P0"}]
J
cat > "$T/items.json" <<'J'
[{"step":"B1","title":"fix a","files":["tools/a"],"problem":"p","found":"f","approach":"a","accept":"a passes. Extra claim."}]
J
: > "$T/log"
# fake post: refuses the first REFUSE posts with the gate's text
cat > "$T/say" <<EOF2
#!/bin/sh
n=\$(cat $T/n 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $T/n
if [ "\$n" -le "\$REFUSE" ]; then
  printf 'refused by the evidence gate (#1607):\n  - no evidence entry for "Files: tools/a"\n' >&2
  exit 2
fi
cp "\$5" $T/posted.md
EOF2
cat > "$T/rev" <<EOF2
#!/bin/sh
cat > $T/prompt
echo "BRAND NEW LINE"
sed -n '/^Post:\$/,\$p' $T/prompt | tail -n +2 \\
  | sed -e 's/^Files: tools.a/Files: tools\/aa/' -e 's/ Extra claim\\.//'
EOF2
chmod +x "$T/say" "$T/rev"
go() {  # $1 = how many posts the fake refuses
  rm -rf "$T/ps" "$T/n" "$T/posted.md"
  env REFUSE="$1" PLANNER_CHAIN=0 CLAIM_GATE_HOOK=/nonexistent \
    PLANNER_CARDS_CMD="cat $T/cards.json" \
    PLANNER_DRAFT_CMD="cat $T/items.json" \
    PLANNER_MAIN_LOG_CMD="cat $T/log" PLANNER_POST_CMD="$T/say" \
    PLANNER_REVISE_CMD="$T/rev" PLANNER_SCAN_CMD=true \
    PLANNER_ROUTER_STATE="$T/none" \
    python3 -I "$D/modules/runner/start-planner-run" \
    --state-dir "$T/ps" >/dev/null 2>&1
}
res() { tail -1 "$T/ps/planner-ticks.jsonl" | python3 -c \
  'import json,sys; print(json.load(sys.stdin)["result"])'; }
go 1
[ "$(res)" = posted ] && ok "(a) refused once -> posted" \
  || no "(a) refused once -> posted: $(res)"
grep -q "^Acceptance: a passes\.$" "$T/posted.md" 2>/dev/null \
  && ok "(a) revised text posted" || no "(a) revised text posted"
! grep -q "BRAND NEW\|tools/aa" "$T/posted.md" \
  && ok "(a) added and reworded lines not posted" \
  || no "(a) added or reworded line posted"
! grep -q "Extra claim" "$T/posted.md" \
  && ok "(a) sentence drop kept" || no "(a) sentence drop"
grep -q 'Files: tools/a"' "$T/prompt" \
  && grep -q "^Quoted parts:" "$T/prompt" \
  && ok "(a) prompt holds the quote" || no "(a) prompt quote"
grep -q '^Evidence:' "$T/posted.md" 2>/dev/null \
  && ok "(a) revised post has Evidence" || no "(a) Evidence"
go 2
[ "$(res)" = refused ] && ok "(b) refused twice -> refused" \
  || no "(b) refused twice -> refused: $(res)"
[ "$(cat "$T/n")" = 2 ] && ok "(b) 2 posts tried" || no "(b) posts: $(cat "$T/n")"
[ -s "$T/ps/planner-last-draft.md" ] && ok "(b) draft kept" \
  || no "(b) draft kept"
grep -q 'no evidence entry' "$T/ps/planner-ticks.jsonl" \
  && ok "(b) why = refused lines" || no "(b) why = refused lines"
go 0
[ "$(res)" = posted ] && [ "$(cat "$T/n")" = 1 ] \
  && ok "no refusal: one post" || no "no refusal: one post"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$PGR_MUT" ]; then
  r=$("$M" modules/runner/start-planner-run \
    'refused = refused_lines(err)' 'refused = None; return 0' -- \
    env PGR_MUT=1 bash tests/test_planner_gate_revise.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: drop revise caught" \
    || no "mutation: drop revise caught"
  r=$("$M" modules/runner/start-planner-run \
    'out = only_drops(body, out)' 'pass' -- \
    env PGR_MUT=1 bash tests/test_planner_gate_revise.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: no line filter caught" \
    || no "mutation: no line filter caught"
fi
exit $fail
