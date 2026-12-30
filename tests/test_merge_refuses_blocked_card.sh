#!/bin/bash
# #2541: self-merge-pr and hand-merge-pr refuse a PR whose card is
# labelled blocked (or whose labels cannot be read); the sweep skips
# it with one log line. Fake gh. card_blocked.py is unit-tested here;
# the full tool runs (refused, merge never called) are in
# tests/test_self_merge_pr.sh and tests/test_hand_merge_pr.sh.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1"; fi; }
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in
  "api repos/o/board/issues/"*"/labels?per_page=100")
    [ -f "$T/fail" ] && exit 1; cat "$T/labels.json" ;;
  "api repos/o/board/issues?labels=blocked&state=open&per_page=100")
    [ -f "$T/fail" ] && exit 1; echo '[{"number":7}]' ;;
  *) exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"
export REPO=o/board BOARD_CONFIG=/dev/null
cb() { PYTHONPATH="$D/tools" python3 -c 'import sys,card_blocked as c
print(c.refusal(sys.argv[1], sys.argv[2]) or "ok")' "$1" "$T/bin/gh"; }
echo '[{"name":"blocked"},{"name":"worker-ok"}]' >"$T/labels.json"
t "blocked card: refused" '[ "$(cb "#7 Do it")" = "card #7 is blocked, not merged" ]'
t "part of: card found" '[ "$(cb "Docs (part of #7)")" = "card #7 is blocked, not merged" ]'
t "one REST call" 'grep -qx "api repos/o/board/issues/7/labels?per_page=100" "$T/gh.log"'
echo '[{"name":"worker-ok"}]' >"$T/labels.json"
t "unblocked card: ok" '[ "$(cb "#7 Do it")" = ok ]'
echo 'junk' >"$T/labels.json"
t "junk labels: refused" 'cb "#7 x" | grep -q "cannot read its labels"'
echo '[]' >"$T/labels.json"; touch "$T/fail"
t "failed read: refused" 'cb "#7 x" | grep -q "cannot read its labels (fail closed)"'
rm -f "$T/fail"
t "no card in title: refused" 'cb "Do it" | grep -q "no card number"'
t "no board repo: refused" 'REPO= cb "#7 x" | grep -q "no board repo"'
bc() { PYTHONPATH="$D/tools" python3 -c 'import sys,card_blocked as c
print(sorted(c.blocked_cards(sys.argv[1]) or []))' "$T/bin/gh"; }
t "blocked_cards: one list" '[ "$(bc)" = "['"'"'7'"'"']" ]'
# Sweep: is_blocked skips the PR of card 7, one log line, one list.
rm -f "$T/gh.log"
# shellcheck disable=SC2034  # out is read inside the t eval strings
out=$(cd "$T" && PATH="$T/bin:$PATH" python3 -c '
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("sweep", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("sweep", ld))
ld.exec_module(m)
m.log = lambda s: print("LOG", s)
o = type("S", (), {"gh": "gh", "is_blocked": m.Sweep.is_blocked})()
print(o.is_blocked({"number": 30, "title": "#7 x"}),
      o.is_blocked({"number": 30, "title": "#7 x"}),
      o.is_blocked({"number": 31, "title": "#8 x"}))
' "$D/tools/route-merge-green-prs" 2>&1)
t "sweep: blocked skipped, other not" 'grep -qx "True True False" <<<"$out"'
t "sweep: one log line" '[ "$(grep -c "^LOG PR 30: card #7 blocked, skipped$" <<<"$out")" = 1 ]'
t "sweep: one gh call" '[ "$(wc -l <"$T/gh.log")" = 1 ]'
# #3795: a blocked card a worker is assigned to does not hold its PRs.
echo '[{"name":"blocked"}]' >"$T/labels.json"
export STATE_DIR="$T/state"; mkdir -p "$STATE_DIR/ASSIGN"
echo 7 >"$STATE_DIR/ASSIGN/claude9"
t "assigned: not refused" '[ "$(cb "#7 Do it")" = ok ]'
bp() { PYTHONPATH="$D/tools" python3 -c 'import sys,card_blocked as c
p = {}
print(sorted(c.blocked_cards(sys.argv[1], p) or []), p)' "$T/bin/gh"; }
t "assigned: left out of blocked_cards" '[ "$(bp)" = "[] {'"'7': 'claude9'"'}" ]'
echo 8 >"$STATE_DIR/ASSIGN/claude9"
t "assignment on another card: refused" '[ "$(cb "#7 Do it")" = "card #7 is blocked, not merged" ]'
t "assignment on another card: still listed" '[ "$(bp)" = "['"'7'"'] {}" ]'
rm -rf "$STATE_DIR/ASSIGN"; mkdir -p "$STATE_DIR"
t "no assignment: refused" '[ "$(cb "#7 Do it")" = "card #7 is blocked, not merged" ]'
mkdir -p "$STATE_DIR/ASSIGN"; echo 7 >"$STATE_DIR/ASSIGN/claude9"; chmod 000 "$STATE_DIR/ASSIGN/claude9"
if [ ! -r "$STATE_DIR/ASSIGN/claude9" ]; then
t "unreadable ASSIGN file: refused" '[ "$(cb "#7 Do it")" = "card #7 is blocked, not merged" ]'
fi
chmod 600 "$STATE_DIR/ASSIGN/claude9"; echo junk >"$STATE_DIR/ASSIGN/claude9"
t "junk ASSIGN file: refused" '[ "$(cb "#7 Do it")" = "card #7 is blocked, not merged" ]'
echo 7 >"$STATE_DIR/ASSIGN/claude9"
# shellcheck disable=SC2034  # out is read inside the t eval strings
out=$(cd "$T" && PATH="$T/bin:$PATH" python3 -c '
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("sweep", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("sweep", ld))
ld.exec_module(m)
m.log = lambda s: print("LOG", s)
o = type("S", (), {"gh": "gh", "is_blocked": m.Sweep.is_blocked})()
print(o.is_blocked({"number": 30, "title": "#7 x"}),
      o.is_blocked({"number": 30, "title": "#7 x"}))
' "$D/tools/route-merge-green-prs" 2>&1)
t "sweep: assigned PR not held" 'grep -qx "False False" <<<"$out"'
t "sweep: one assigned log line" '[ "$(grep -c "^LOG PR 30: card #7 blocked, but assigned to claude9: not held$" <<<"$out")" = 1 ]'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
