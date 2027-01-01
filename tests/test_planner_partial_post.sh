#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4250: a refused draft still posts its clean items.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
# #4758: a run-mutation copy is its own repo without origin/main, so
# drop_false_quotes (#4481) cut the (d) quote there. Give it a
# one-file origin/main holding tools/check-claims (git plumbing).
if ! git -C "$D" rev-parse -q --verify origin/main >/dev/null; then
  b=$(git -C "$D" hash-object -w tools/check-claims)
  t=$(printf '100644 blob %s\tcheck-claims\n' "$b" \
    | git -C "$D" mktree)
  t=$(printf '040000 tree %s\ttools\n' "$t" | git -C "$D" mktree)
  c=$(git -C "$D" -c user.name=t -c user.email=t@t commit-tree \
    "$t" -m t)
  git -C "$D" update-ref refs/remotes/origin/main "$c"
fi
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
cat > "$T/cards.json" <<'J'
[{"number":1728,"state":"OPEN","status":"Now","labels":["P0"],"title":"P0"}]
J
cat > "$T/items.json" <<'J'
[{"step":"B1","title":"fix a","files":["tools/a"],"problem":"p","found":"f","approach":"a","accept":"a passes."},
{"step":"B2","title":"fix b","files":["tools/b"],"problem":"shared flawed claim here.","found":"f","approach":"a","accept":"b passes."},
{"step":"B3","title":"fix c","files":["tools/c"],"problem":"shared flawed claim here.","found":"f","approach":"a","accept":"c passes."},
{"step":"B4","title":"fix d","files":["tools/d"],"problem":"p","found":"f","approach":"a","accept":"d passes."}]
J
: > "$T/log"
# fake post: MODE=limit refuses a post with more than 2 items;
# MODE=quote refuses any post holding a shared quoted claim
cat > "$T/say" <<EOF2
#!/bin/sh
n=\$(cat $T/n 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $T/n
c=\$(grep -c '^Files:' "\$5")
if [ "\$MODE" = limit ] && [ "\$c" -gt 2 ]; then
  printf 'refused by the evidence gate (#1607):\n  - refused: 23 claims, the limit is 15: split the reply\n' >&2
  exit 2
fi
if [ "\$MODE" = quote ] && grep -q 'shared flawed claim' "\$5"; then
  printf 'refused by the evidence gate (#1607):\n  - no evidence entry for "shared flawed claim here."\n' >&2
  exit 2
fi
if [ "\$MODE" = all ]; then
  printf 'refused by the evidence gate (#1607):\n  - no evidence entry for "Files: tools/a"\n  - no evidence entry for "Files: tools/b"\n  - no evidence entry for "Files: tools/c"\n  - no evidence entry for "Files: tools/d"\n' >&2
  exit 2
fi
cp "\$5" $T/posted.\$n.md
cat "\$5" >> $T/posted.all
EOF2
# reviser that reflows: every line changed, so only_drops keeps none
cat > "$T/rev" <<'EOF2'
#!/bin/sh
cat > /dev/null
echo "**Reflowed** text, nothing like the draft"
EOF2
chmod +x "$T/say" "$T/rev"
go() {  # $1 = fake post mode
  rm -rf "$T/ps" "$T/n" "$T"/posted.*
  env MODE="$1" PLANNER_CHAIN=0 CLAIM_GATE_HOOK=/nonexistent \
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
go limit
[ "$(res)" = posted ] && ok "(a) over the limit -> posted" \
  || no "(a) over the limit: $(res)"
[ "$(grep -c '^Files:' "$T/posted.all")" = 4 ] \
  && ok "(a) all 4 items posted in parts" || no "(a) items posted"
go quote
[ "$(res)" = posted ] && ok "(b) reflowing reviser -> posted" \
  || no "(b) reflowing reviser: $(res)"
grep -q 'Files: tools/a' "$T/posted.all" \
  && grep -q 'Files: tools/d' "$T/posted.all" \
  && ! grep -q 'shared flawed' "$T/posted.all" \
  && ok "(b) clean items posted, quoted one dropped" \
  || no "(b) clean items posted"
[ -s "$T/ps/planner-revise-raw.txt" ] \
  && ok "(b) raw reviser output kept" || no "(b) raw output kept"
go all
[ "$(res)" = refused ] && ! ls "$T"/posted.* >/dev/null 2>&1 \
  && ok "(c) every item refused -> nothing posted" \
  || no "(c) all refused: $(res)"
# #4263: one item over the limit is trimmed, quotes kept
cat > "$T/items1.json" <<'J'
[{"step":"B1","title":"fix a","files":["tools/a"],"problem":"p one. p two. p three.","found":"f one. f two. tools/check-claims:78 says: \"MAX_CLAIMS, MAX_EVIDENCE, MAX_REPLY = 15\".","approach":"a one. a two. a three.","accept":"a passes."}]
J
cat > "$T/say1" <<EOF2
#!/bin/sh
n=\$(cat $T/n 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $T/n
if [ "\$MODE" = fit ] || [ "\$(grep -c 'two\\.' "\$5")" -gt 2 ]; then
  printf 'refused by the evidence gate (#1607):\n  - refused: 17 claims, the limit is 15: split the reply\n' >&2
  exit 2
fi
cp "\$5" $T/posted.\$n.md; cat "\$5" >> $T/posted.all
EOF2
chmod +x "$T/say1"
rm -rf "$T/ps" "$T/n" "$T"/posted.*
cp "$T/items.json" "$T/items4.json"; cp "$T/items1.json" "$T/items.json"
cp "$T/say1" "$T/say"
env MODE=x PLANNER_CHAIN=0 CLAIM_GATE_HOOK=/nonexistent \
  PLANNER_CARDS_CMD="cat $T/cards.json" PLANNER_DRAFT_CMD="cat $T/items.json" \
  PLANNER_MAIN_LOG_CMD="cat $T/log" PLANNER_POST_CMD="$T/say" \
  PLANNER_REVISE_CMD="$T/rev" PLANNER_SCAN_CMD=true \
  PLANNER_ROUTER_STATE="$T/none" \
  python3 -I "$D/modules/runner/start-planner-run" --state-dir "$T/ps" >/dev/null 2>&1
[ "$(res)" = posted ] && ok "(d) one item over limit -> trimmed, posted" \
  || no "(d) one item: $(res)"
grep -q 'tools/check-claims:78 says: "MAX_CLAIMS' "$T/posted.all" \
  && ok "(d) quoted line kept" || no "(d) quoted line kept"
! grep -q 'a three' "$T/posted.all" && grep -q 'p one' "$T/posted.all" \
  && ok "(d) unquoted tail cut, first sentence kept" || no "(d) cut"
rm -rf "$T/ps" "$T/n" "$T"/posted.*
env MODE=fit PLANNER_CHAIN=0 CLAIM_GATE_HOOK=/nonexistent \
  PLANNER_CARDS_CMD="cat $T/cards.json" PLANNER_DRAFT_CMD="cat $T/items.json" \
  PLANNER_MAIN_LOG_CMD="cat $T/log" PLANNER_POST_CMD="$T/say" \
  PLANNER_REVISE_CMD="$T/rev" PLANNER_SCAN_CMD=true \
  PLANNER_ROUTER_STATE="$T/none" \
  python3 -I "$D/modules/runner/start-planner-run" --state-dir "$T/ps" >/dev/null 2>&1
grep -q 'cannot fit the claim limit' "$T/ps/planner-ticks.jsonl" \
  && ok "(e) cannot fit -> said in the tick row" || no "(e) tick row"
# #4758: each refused part names its keys and its own reason
cp "$T/items4.json" "$T/items.json"
cat > "$T/say" <<EOF2
#!/bin/sh
c=\$(grep -c '^Files:' "\$5")
if [ "\$c" -gt 2 ]; then
  printf 'refused by the evidence gate (#1607):\n  - refused: 23 claims, the limit is 15: split the reply\n' >&2
  exit 2
fi
if grep -q 'Files: tools/a' "\$5"; then
  printf 'refused by the evidence gate (#1607):\n  - no evidence entry for "alpha"\n' >&2
  exit 2
fi
printf 'refused by the evidence gate (#1607):\n  - no evidence entry for "omega"\n' >&2
exit 2
EOF2
chmod +x "$T/say"
go x
row=$(tail -1 "$T/ps/planner-ticks.jsonl")
echo "$row" | grep -q 'part B1,B2 not posted: no evidence entry for \\"alpha' \
  && echo "$row" | grep -q 'part B3,B4 not posted: no evidence entry for \\"omega' \
  && ok "(f) row names both parts and reasons" || no "(f) row: $row"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$PGR_MUT" ]; then
  r=$("$M" modules/runner/start-planner-run \
    'except NothingKept:' 'except ZeroDivisionError:' -- \
    env PGR_MUT=1 bash tests/test_planner_partial_post.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: no fallback caught" \
    || no "mutation: no fallback caught"
  r=$("$M" modules/runner/start-planner-run \
    'if code == 2 and m and len(items) == 1:' 'if False:' -- \
    env PGR_MUT=1 bash tests/test_planner_partial_post.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: no trim caught" \
    || no "mutation: no trim caught"
  r=$("$M" modules/runner/start-planner-run \
    'if code == 2 and GATE_REFUSED in err and LIMIT_RE.search(err):' \
    'if False:' -- \
    env PGR_MUT=1 bash tests/test_planner_partial_post.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: no parts caught" \
    || no "mutation: no parts caught"
  r=$("$M" modules/runner/start-planner-run \
    'f"{last_reason(err)}; ")' 'f"")' -- \
    env PGR_MUT=1 bash tests/test_planner_partial_post.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: no part reason caught" \
    || no "mutation: no part reason caught"
fi
exit $fail
