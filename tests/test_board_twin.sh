#!/usr/bin/env bash
# Tests #1641: `board add` refuses a likely twin (shared file path in the
# bodies + 2 shared key title terms), exit 3; siblings pass; --not-twin
# overrides and keeps the reason. Fake gh, no network.
# Usage: bash tests/test_board_twin.sh
# shellcheck disable=SC2016,SC2034  # checks are eval'd strings
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
B="python3 -I $ROOT/tools/board"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/gl GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd REFLECT_ENV=$T/none.env LINK_REPO=
export BOARD_QA=$T/qa.tsv CALLS=$T/calls EXTRA=$T/extra.json SEARCH=$T/search.json
mkdir -p "$T/sd"; : > "$T/snap"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
extra = json.load(open(os.environ["EXTRA"])) if os.path.exists(os.environ["EXTRA"]) else []
open(os.environ["CALLS"], "a").write(" ".join(a) + "\n")
if a[:2] == ["issue", "list"] and "--search" in a:
    # #4109: the exact title search; SEARCH rows only show up here
    s = os.environ.get("SEARCH", "")
    print(open(s).read() if s and os.path.exists(s) else "[]")
elif a[:2] == ["issue", "list"]:
    print(json.dumps([
      {"number": 1591, "title": "approve-pr: tier P exit 4 on a clean PR",
       "body": "Bug in tools/approve-pr: tier P gives exit 4."},
      {"number": 1700, "title": "Deploy tool phase 2: reload units",
       "body": "Edit tools/deploy-main."},
      {"number": 2227, "title": "Secretary digest: approval queue summary line",
       "body": "The digest reads tools/approval-queue output.\nFiles: tools/secretary, tests/test_secretary.sh"},
      {"number": 1800, "title": "Router claim gate: stale lock retry",
       "body": "Files: tools/route-start, tests/test_route_start.sh"},
      {"number": 3001, "title": "Session facts: one Decisions proposed line",
       "body": "Files: tools/run-mutation, tests/x.sh"},
      {"number": 3002, "title": "Chat: show the time next to the receptionist labels",
       "body": "Files: wiki/ux-principles.md, tests/y.sh"},
      {"number": 3003, "title": "Unique thing: solo gizmo flag",
       "body": "Files: tools/solo-gizmo"}] + extra))
elif a[:2] == ["issue", "create"]:
    print("https://example.invalid/O/R/issues/99")
elif a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I99"}))
elif a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if 'field(name:"Status")' in q:
        print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P1", "field": {"id": "F1", "options": [
            {"name": n, "id": "o" + n[:2]} for n in ("Now", "Queued", "Done", "Verify")]}}}}}))
    else:
        print("{}")
else:
    print("")
STUB
chmod +x "$T/gh"

add() { : > "$CALLS"; out=$($B add Queued "$@" 2>&1); rc=$?; }

add "P0 #1420: approve-pr tier P exit 4 again" "tools/approve-pr returns exit 4 for tier P"
check "1 twin refused, exit 3" '[ $rc = 3 ] && ! grep -q "issue create" "$CALLS"'
check "2 names the twin" 'echo "$out" | grep -q "#1591 looks like a twin: approve-pr: tier P"'
add "Fix tier P exit 4 in approve-pr (3rd report)" "see tools/approve-pr, modules/x"
check "3 other wording, same file: refused" '[ $rc = 3 ]'
add "approve-pr tier exit" "The approve gate in tests/test_approve.sh"
check "4 terms shared but no shared path: passes" '[ $rc = 0 ]'
add "Other tool: tier P exit 4 in deploy" "tools/deploy-main"
check "5 shared path but 1 shared term: passes" '[ $rc = 0 ]'
add "Deploy tool phase 3: reload units" "Edit tools/deploy-main."
check "6 phase 2 vs phase 3 sibling passes" '[ $rc = 0 ]'
add "Deploy tool reload units (same work)" "Edit tools/deploy-main."
check "7 same words, no phase marker: refused" '[ $rc = 3 ]'
add "Manager step from PR 1: #1591 approve-pr tier P exit 4" "tools/approve-pr"
check "11 follow-up naming #1591 is not its twin" '[ $rc = 0 ]'
add "approve-pr tier P exit 4 for #15910" "tools/approve-pr"
check "12 #15910 does not count as naming #1591" '[ $rc = 3 ]'
add "approve-pr tier P exit 4 again" "tools/approve-pr" --not-twin "#1591: other bug, merged"
check "8 --not-twin passes" '[ $rc = 0 ]'
check "9 reason is in the body" 'grep -q "Not a twin of #1591: other bug, merged" "$CALLS"'
add "x" "y" --not-twin "#1591"
check "10 --not-twin without reason: usage" '[ $rc = 2 ] || echo "$out" | grep -qi usage'
# #2446: when both cards have a Files line, compare planned paths only
add "Approval queue: digest of stale approvals" "Mentions tools/approval-queue in passing.
Files: tools/approve-pr, tests/test_approve.sh"
check "13 Files lines share no path (#2444 vs #2227): passes" '[ $rc = 0 ]'
add "Router claim gate: stale lock timeout" "Files: tests/test_route_start.sh, tools/board"
check "14 Files lines share a path + 2 terms: refused" '[ $rc = 3 ]'
add "Secretary digest: approval queue wording" "Reword the line in tools/approval-queue."
check "15 no Files line: matches by text paths" '[ $rc = 3 ]'
# #3463: a path many open cards name is no twin evidence
crowd() { python3 -I -c 'import json,sys; print(json.dumps([{"number":4000+i,"title":"Filler %d"%i,"body":"Files: "+sys.argv[1]} for i in range(5)]))' "$1" > "$EXTRA"; }
add "Console runner: run_survey.py runs one read-only survey session" "Files: tools/run-mutation, tests/z.sh"
check "16 control: shares a path only 2 open cards name: refused" '[ $rc = 3 ]'
crowd tools/run-mutation
add "Console runner: run_survey.py runs one read-only survey session" "Files: tools/run-mutation, tests/z.sh"
check "17 shared path named by 5 more open cards: passes" '[ $rc = 0 ]'
crowd wiki/ux-principles.md
add "Receptionist front desk: chat badge" "Files: wiki/ux-principles.md, tests/w.sh"
check "18 crowded wiki path: passes" '[ $rc = 0 ]'
add "Solo gizmo flag: unique thing wording" "Files: tools/solo-gizmo"
check "19 path no other open card names + 2 terms: refused" '[ $rc = 3 ]'
rm -f "$EXTRA"
# #3499: weak shared words are no twin evidence
one() { python3 -I -c 'import json,sys; print(json.dumps([{"number":5000,"title":sys.argv[1],"body":"Files: "+sys.argv[2]}]))' "$1" "$2" > "$EXTRA"; }
one "Survey runner: assign-of-1199 held card" tools/survey-gizmo
add "Read-only survey of assign-of-1199 state" "Files: tools/survey-gizmo"
check "20 only survey + assign-of-1199 shared: passes" '[ $rc = 0 ] && grep -q "issue create" "$CALLS"'
one "Survey runner: py held card" tools/survey-gizmo
add "Read-only survey of py state" "Files: tools/survey-gizmo"
check "21 only survey + py shared: passes" '[ $rc = 0 ] && grep -q "issue create" "$CALLS"'
one "Console gadget: restart loop banner" modules/console-runner/README.md
add "Restart loop: tidy banner text" "Files: modules/console-runner/README.md"
check "22 2 terms, only README.md shared: passes" '[ $rc = 0 ] && grep -q "issue create" "$CALLS"'
one "Console runner: survey session cap" tools/console-gizmo
add "Console runner: banner wording" "Files: tools/console-gizmo"
check "23 only the area prefix shared: passes" '[ $rc = 0 ] && grep -q "issue create" "$CALLS"'
one "Console runner: retry the survey session" tools/console-gizmo
add "Console runner: retry survey session on timeout" "Files: tools/console-gizmo"
check "24 real twin, same verb + object: exit 3" '[ $rc = 3 ]'
rm -f "$EXTRA"
# #3679: a leading step key is not the area
cat > "$T/unit.py" <<'PY'
import importlib.machinery, sys
b = importlib.machinery.SourceFileLoader("board", sys.argv[1]).load_module()
f = {"body": "Files: tools/board"}
def tw(x, y):
    return b.likely_twin((x, f["body"]), (y, f["body"]))
r = []
r.append(not tw("dl-e79a33ed: Manager start: log the command line of the other process",
                "dl-fdf70070: Manager start: skip claude -p runs in the same check"))
r.append(all(b.area_prefix(t + ": Manager start: x") == "manager start"
             for t in ("dl-e79a33ed", "CR-urllock", "3")))
r.append(b.area_prefix("4: CR-urllock: Console runner URL lock: x") == "console runner url lock")
r.append(b.area_prefix("3: CR-uninstall: Console runner: x") == "console runner")
r.append(b.area_prefix("Console runner: x") == "console runner")
r.append("main" not in b.twin_terms("Pain diagnose: report a tree off main"))
r.append(tw("dl-aaaa1111: Router split: log left-out plan items",
            "LO-log: Router split: log left-out plan items"))
print(r)
sys.exit(0 if all(r) else 1)
PY
out=$(python3 -I "$T/unit.py" "$ROOT/tools/board" 2>&1); rc=$?
check "25 step key skipped in area; real twins match" '[ $rc = 0 ]'
# #4109: exact title + body twin, found by search (outside any window)
cat > "$SEARCH" <<'J'
[{"number": 6001, "title": "Zeta: wholly odd wording", "body": "[L3 claude2] Plain  words,\n no path."},
 {"number": 6002, "title": "Zeta: wholly odd wording extra", "body": "[L4] Plain words, no path."}]
J
add "Zeta: wholly odd wording" "Plain words, no path."
check "26 same title + body: exit 3, names #6001" '[ $rc = 3 ] && echo "$out" | grep -q "#6001 has the same title and body" && ! grep -q "issue create" "$CALLS"'
check "27 searched by exact title" 'grep -q "in:title \"Zeta: wholly odd wording\"" "$CALLS"'
add "Zeta: wholly odd wording" "Other words entirely."
check "28 same title, other body: passes" '[ $rc = 0 ] && grep -q "issue create" "$CALLS"'
add "Zeta: wholly odd wording" "Plain words, no path." --not-twin "#6001: redo"
check "29 --not-twin overrides the exact check" '[ $rc = 0 ]'
echo '{"x":1}' > "$SEARCH"
add "Zeta: wholly odd wording" "Plain words, no path."
check "30 bad search answer: warns, files" '[ $rc = 0 ] && echo "$out" | grep -q "exact twin check skipped"'
rm -f "$SEARCH"
# #4760: a card whose work is merged (QA watch row, or Verify) is no twin
printf '1591\tPR9\tmerged\n' > "$BOARD_QA"
add "Fix tier P exit 4 in approve-pr (3rd report)" "see tools/approve-pr, modules/x"
check "31 twin of a QA-watch card: passes" '[ $rc = 0 ] && grep -q "issue create" "$CALLS"'
add "Deploy tool reload units (same work)" "Edit tools/deploy-main."
check "32 control: twin of an unmerged card still refused" '[ $rc = 3 ]'
rm -f "$BOARD_QA"
cat > "$T/unit2.py" <<'PY'
import importlib.machinery, sys
b = importlib.machinery.SourceFileLoader("board", sys.argv[1]).load_module()
class B:
    def cached_items(self):
        return [{"status": "Verify", "content": {"number": 1591}},
                {"status": "Now", "content": {"number": 1700}}, {"status": "Verify", "content": {}}]
got = b.merged_work_numbers(B())
tw = b.find_twin("O/R", "Fix tier P exit 4 in approve-pr", "tools/approve-pr", got)
r = [got == {"1591"}, tw is None, b.find_twin("O/R", "Fix tier P exit 4 in approve-pr", "tools/approve-pr") is not None]
print(r); sys.exit(0 if all(r) else 1)
PY
out=$(python3 -I "$T/unit2.py" "$ROOT/tools/board" 2>&1); rc=$?
check "33 Verify card skipped; without skip it is a twin" '[ $rc = 0 ]'
# #4760 review: the twin check reads the manager repo for a --manager card
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\nMANAGER_REPO=O/M\n' > "$T/board.env"
add "Fix tier P exit 4 in approve-pr (3rd report)" "see tools/approve-pr, modules/x" --manager
check "34 --manager: twin check and exact check read the manager repo" '[ $rc = 3 ] && grep -q "issue list -R O/M --state open" "$CALLS" && grep -q "issue list -R O/M .*--search" "$CALLS" && ! grep -q "issue list -R O/R" "$CALLS"'
add "Fix tier P exit 4 in approve-pr (3rd report)" "see tools/approve-pr, modules/x"
check "35 no --manager: reads the worker repo" '[ $rc = 3 ] && grep -q "issue list -R O/R --state open" "$CALLS" && ! grep -q "issue list -R O/M" "$CALLS"'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
