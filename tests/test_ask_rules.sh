#!/bin/bash
# Tests for the answer-button rule table (#284): one case per state,
# plus a scan that every ask marker a script sends fits the table.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# pk 'json list newest first' [verify]: prints "state buttons k/total"
pk() { python3 -I - "$1" "${2:-0}" <<PY
import json, sys
sys.path.insert(0, "$ROOT/modules/comms-app")
import ask_rules as r
p = r.pick(json.loads(sys.argv[1]), sys.argv[2] == "1")
print(p.state, "|".join(p.buttons), f"{p.k}/{p.total}")
PY
}
out=$(pk '["[claude] shipped, please try it"]')
check "T1 shipped, waiting for test -> test buttons" '[ "$out" = "test ok tested it, it works|test failed 0/0" ]'
out=$(pk '["[claude] done, merged"]' 1)
check "T2 card in Verify, Claude spoke last -> test buttons (#264)" '[[ "$out" == "test ok tested it"* ]]'
out=$(pk '["[claude] done, merged"]' 0)
check "T3 plain note, not Verify -> none" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] Blocked until CI is green, then merge and Verify"]' 1)
check "B1 #405 sentence in Verify -> none" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] Blocked until CI is green, then merge and Verify"]' 0)
check "B2 #405 sentence, not Verify -> none (bare verify)" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] waiting on CI, not ready yet"]' 1)
check "B3 waits on CI in Verify -> none" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] ready to test"]' 0)
check "B4 ready to test -> test" '[[ "$out" == "test "* ]]'
out=$(pk '["[claude] unblocked, merged, ready to test"]' 0)
check "B5 unblocked is not blocked -> test" '[[ "$out" == "test "* ]]'
out=$(pk '["[claude] pick?\n<!-- ask: red | blue -->"]')
check "Q1 question with options -> those options" '[ "$out" = "question red|blue|Explain first 1/1" ]'
out=$(pk '["thanks","[claude] pick?\n<!-- ask: red | blue -->"]')
check "Q2 new user comment after the question -> answered, none" '[ "$out" = "none  0/0" ]'
out=$(pk '["thanks","[claude] shipped, please try it"]' 1)
check "N1 new user comment after test prompt -> no stale buttons" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] shipped, try it","[claude] q\n<!-- ask: a | b -->"]')
check "N2 newer Claude comment ends the question, re-picks test" '[[ "$out" == "test "* ]]'
out=$(pk '["a","[claude] two\n<!-- ask: x|y -->\n<!-- ask: p|q -->"]')
check "Q3 two questions, one answer -> second question" '[ "$out" = "question p|q|Explain first 2/2" ]'
out=$(pk '[]')
check "N3 no comments -> none" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] FYI\n<!-- ask: reply in a comment -->"]')
check "Q4 lone long hint is not a button" '[ "$out" = "question  1/1" ]'
out=$(pk '["[claude] ready\n<!-- ask: yes|no -->"]' 1)
check "Q5 open question beats the Verify column" '[[ "$out" == "question yes|no"* ]]'
# #2673: a bullet that quotes a marker is not an ask, even in Verify
out=$(pk '["[claude] notes:\n- marker is \"<!-- ask: ok|problem -->\" here"]' 1)
check "Q6 quoted marker in a bullet -> no question (#2673)" '[[ "$out" != question* ]]'
out=$(pk '["[claude] notes:\n- marker is \"<!-- ask: ok|problem -->\" here"]' 0)
check "Q7 quoted marker, not Verify -> no buttons (#2673)" '[ "$out" = "none  0/0" ]'
out=$(pk '["[claude] how to test\n1. open it\n<!-- ask: ok|problem -->"]')
check "Q8 marker on its own last line -> asks (#2673)" '[ "$out" = "question ok|problem|Explain first 1/1" ]'
out=$(pk '["[claude] see `<!-- ask: a|b -->` and\n<!-- ask: x|y -->"]')
check "Q9 only the line-ending marker counts (#2673)" '[ "$out" = "question x|y|Explain first 1/1" ]'
# every marker a script sends fits the table
out=$(cd "$ROOT" && python3 -I - <<'PY'
import re, subprocess, sys
sys.path.insert(0, "modules/comms-app")
import ask_rules as r
files = subprocess.run(["git", "ls-files", "tools", "modules"], capture_output=True, text=True).stdout.split()
n = 0
for f in files:
    # modules/pain: "<!-- ask: -->" is a slim() placeholder, never sent
    if "/tests/" in f or f.endswith((".md", ".in")) or "serve-comms-app" in f or f.startswith("modules/pain/"):
        continue
    try:
        t = open(f, encoding="utf-8").read()
    except (OSError, UnicodeDecodeError):
        continue
    for m in re.findall(r"<!--\s*ask:\s*([^\n]*?)\s*-->", t):
        n += 1
        for b in r.check_marker(m):
            print(f"BAD {f}: {m!r}: {b}")
print("scanned", n)
PY
)
check "S1 every ask marker in tools/ and modules/ fits the table" 'echo "$out" | grep -q "^scanned [1-9]" && ! echo "$out" | grep -q "^BAD"'
for m in "a||b" "a|a" "x|y|z|1|2|3|4" "$(printf 'x%.0s' {1..41})" ""; do
  out=$(python3 -I -c 'import sys; sys.path.insert(0,sys.argv[1]); import ask_rules as r; print(r.check_marker(sys.argv[2]))' "$ROOT/modules/comms-app" "$m")
  check "S2 bad marker '${m:0:12}' is caught" '[ "$out" != "[]" ]'
done
out=$(pk '["[claude] q\n<!-- ask: red | Why this? -->"]')
check "E1 option already means why -> no Explain first (#420)" '[ "$out" = "question red|Why this? 1/1" ]'
out=$(pk '["[claude] q\n<!-- ask: a|b|c|d|e -->"]')
check "E2 5 options -> 6th is Explain first (#420)" '[ "$out" = "question a|b|c|d|e|Explain first 1/1" ]'
out=$(pk '["[claude] q\n<!-- ask: a|b|c|d|e|f -->"]')
check "E3 6 options -> no Explain first (#420)" '[ "$out" = "question a|b|c|d|e|f 1/1" ]'
out=$(pk '["[claude] q\n<!-- ask: reply in a comment please -->"]')
check "E4 free-text hint -> no buttons at all (#420)" '[ "$out" = "question  1/1" ]'
out=$(python3 -I -c 'import sys; sys.path.insert(0,sys.argv[1]); import ask_rules as r; print("|".join(r.bad_commands("how to test\n  git x\n```\ngsu y\nls -l\n```\nprose")))' "$ROOT/modules/comms-app")
check "L1 bad_commands keeps only non-gsu lines (#420, #440)" '[ "$out" = "git x|ls -l" ]'
bc() { python3 -I -c 'import sys; sys.path.insert(0,sys.argv[1]); import ask_rules as r; print("|".join(r.bad_commands(sys.argv[2])))' "$ROOT/modules/comms-app" "$1"; }
out=$(bc $'Shipped.\n```bash\ncd ~/x\ngit pull\n```')
check "L2 any text: a shell fence is checked (#440)" '[ "$out" = "cd ~/x|git pull" ]'
out=$(bc $'Diagram:\n```text\na -> b\n```\n```diff\n-x\n```')
check "L3 a text/diff fence is output, not commands (#440)" '[ -z "$out" ]'
out=$(bc $'Note:\n  - nested item\n  curl x')
check "L4 indented lines only count in How to test (#440)" '[ -z "$out" ]'
out=$(bc $'Report:\n```\nAsks: 415; repeats: 207\nclaude2  busy\na -> b\n```')
check "L5 bare fence: report/table/diagram pass (#440)" '[ -z "$out" ]'
out=$(bc $'Run:\n```\ncd ~/x\ngit pull\n```')
check "L6 bare fence: real commands refused (#440)" '[ "$out" = "cd ~/x|git pull" ]'
# #784: indented step lines: only commands count
out=$(bc $'How to test\n1. Open it\n   Expected: a chip shows\n  ls -l\n  sudo x\n  gsu y')
check "L8 indented prose passes; ls/sudo refused (#784)" '[ "$out" = "ls -l|sudo x" ]'
# #785: builtins count without PATH (no /usr/bin/type on CI)
out=$(python3 -I -c 'import sys, shutil; sys.path.insert(0,sys.argv[1]); shutil.which=lambda w: None; import ask_rules as r; print("|".join(r.bad_commands("x\n```\ntype foo\n```")))' "$ROOT/modules/comms-app")
check "L7 bare fence: type refused, PATH or not (#785)" '[ "$out" = "type foo" ]'
# #428: readers know the manager tag "[L4 claude]"
rx() { python3 -I -c 'import sys; sys.path.insert(0,sys.argv[1]); import ask_rules as r; print(r.is_claude(sys.argv[2]))' "$ROOT/modules/comms-app" "$1"; }
out=$(rx "[L4 claude] manager note")
check "R1 ask_rules is_claude accepts [L4 claude] (#428)" '[ "$out" = True ]'
out=$(rx "[L5 claude] not a level")
check "R2 ask_rules is_claude rejects [L5 claude] (#428)" '[ "$out" = False ]'
out=$(pk '["[L4 claude] shipped, please try it"]')
check "R3 [L4 claude] as last comment -> test buttons (#428)" '[ "$out" = "test ok tested it, it works|test failed 0/0" ]'
# comms-app is_claude uses CLAUDE_RX of serve-comms-app.py; read it
# from the source (the file starts a server, so no import)
cx() { python3 -I -c '
import ast, re, sys
t = ast.parse(open(sys.argv[1]).read())
for n in t.body:
    if isinstance(n, ast.Assign) and n.targets[0].id == "CLAUDE_RX" if isinstance(n, ast.Assign) and isinstance(n.targets[0], ast.Name) else False:
        print(bool(eval(compile(ast.Expression(n.value), "x", "eval"), {"re": re}).match(sys.argv[2])))
' "$ROOT/modules/comms-app/serve-comms-app.py" "$1"; }
out=$(cx "[L4 claude] manager note")
check "R4 comms-app CLAUDE_RX accepts [L4 claude] (#428)" '[ "$out" = True ]'
out=$(cx "[user1] hi")
check "R5 comms-app CLAUDE_RX rejects a user tag (#428)" '[ "$out" = False ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
