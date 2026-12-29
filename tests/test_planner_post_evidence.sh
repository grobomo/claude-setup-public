#!/bin/bash
# #2758: the planner post carries its own Evidence part, so the claim
# gate passes it with a trigger word in a title (lesson 2089).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
cat > "$T/cards.json" <<'J'
[{"number":1728,"state":"OPEN","status":"Now","labels":["P0"],"title":"P0"}]
J
cat > "$T/items.json" <<'J'
[{"step":"B1","title":"fix the 1728 card","problem":"p","found":"f","approach":"a","files":["tools/a"],"accept":"a passes"}]
J
: > "$T/log"
cat > "$T/say" <<EOF2
#!/bin/sh
cp "\$5" $T/posted.md
EOF2
chmod +x "$T/say"
env STATE_DIR="$T/st" CLAIM_GATE_HOOK=/nonexistent \
  PLANNER_CARDS_CMD="cat $T/cards.json" \
  PLANNER_DRAFT_CMD="cat $T/items.json" \
  PLANNER_MAIN_LOG_CMD="cat $T/log" PLANNER_POST_CMD="$T/say" \
  PLANNER_ROUTER_STATE="$T/none" \
  python3 -I "$D/modules/runner/start-planner-run" \
  --state-dir "$T/ps" >/dev/null 2>&1
[ -s "$T/posted.md" ] && ok "post sent" || no "post sent"
grep -q '^Evidence:' "$T/posted.md" && ok "has Evidence part" || no "has Evidence part"
cat > "$T/chk.py" <<'EOF2'
import sys
sys.path.insert(0, sys.argv[1] + "/tools")
import claim_gate
t = open(sys.argv[2]).read()
assert "1728 card" in t
p = claim_gate.check(t, "L4 planner")
print(p)
sys.exit(1 if p else 0)
EOF2
STATE_DIR="$T/st" CLAIM_GATE_HOOK=/nonexistent \
  python3 -I "$T/chk.py" "$D" "$T/posted.md" >/dev/null \
  && ok "gate: no problems" || no "gate: no problems"
f=$(sed -n 's/^1\. \(\/.*\)$/\1/p' "$T/posted.md")
grep -q '^starved' "$f" && ok "kept file has starved line" || no "kept file has starved line"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$PPE_MUT" ]; then
  r=$("$M" modules/runner/start-planner-run "$(printf 'if not dry:\n        text = with_evidence(starved_line, text, feed)\n    if has_private_data(text):')" "$(printf 'if not dry:\n        pass\n    if has_private_data(text):')" -- env PPE_MUT=1 bash tests/test_planner_post_evidence.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: caught" || no "mutation: caught"
fi
exit $fail
