#!/usr/bin/env bash
# Tests for tools/ship in a throwaway repo with a fake gh and a fake push
# script (no network). Usage: bash tests/test_ship.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); R=$T/repo
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$R/tools" "$R/mod/a" "$T/f"
cp "$SRC/tools/ship" "$SRC/tools/scan-for-private-data.py" "$R/tools/"
export PII_DENYLIST='mybox-77' HOME=$T/home  # test-only deny-list; never the real one
printf 'mod/a/\tsh mod/a/test.sh\n' > "$R/tools/ship-tests.conf"
echo "v1" > "$R/mod/a/code.txt"
printf 'echo "passed 1, failed 0"; [ ! -e %s/f/editduring ] || echo late >> %s/repo/late.txt; [ ! -e %s/f/testfail ]\n' "$T" "$T" "$T" > "$R/mod/a/test.sh"
# fake push: logs, prints like the real one. With f/editinpush it
# first edits the LIVE tree (an edit landing mid-push), then records
# what it would upload from its source dir (argv 3).
cat > "$R/tools/push-folder-to-github.py" <<PUSH
#!/usr/bin/env python3
import os, sys
F = "$T/f"
open(F + "/pushed", "a").write(sys.argv[4] + "\\n")
open(F + "/pushargs", "a").write(" ".join([sys.argv[1]] + sys.argv[5:]) + "\\n")
sys.argv[1] == "OWNER/BAD" and sys.exit("refused")
if os.path.exists(F + "/editinpush"):
    open("$R/mod/a/code.txt", "a").write("late edit\\n")
    open("$R/late2.txt", "w").write("late\\n")
    src = sys.argv[3]
    open(F + "/pushsrc", "w").write(src + "\\n")
    open(F + "/pushcode", "w").write(open(src + "/mod/a/code.txt").read())
    open(F + "/pushlist", "w").write("\\n".join(sorted(
        os.path.relpath(os.path.join(d, n), src)
        for d, _, ns in os.walk(src) for n in ns)) + "\\n")
print("committed 3 files: abcdef1234567890")
PUSH
export SHIP_ROOT=$R SHIP_REPO=OWNER/REPO GH=$T/gh NO_RUN_SECS=1 F=$T/f SETTLE_SECS=0
# plan gate off for the older tests; tests 11-15 turn it on
export SHIP_REQUIRE_PLAN=0 SHIP_PLAN_FILE=$T/plan
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "api repos/OWNER/REPO/git/trees/main?recursive=1"|"api repos/OWNER/PUB/git/trees/main?recursive=1"|"api repos/OWNER/BAD/git/trees/main?recursive=1") echo "$2" >> "$F/treeq"; cat "$F/tree.json" ;;
  "run list") cat "$F/runs.json" 2>/dev/null || echo "[]" ;;
  "workflow list") cat "$F/wf.json" 2>/dev/null || echo '[{"state":"active"}]' ;;
  "run view")
    if [ "$4" = "--log" ] || [ "$3" = "--job" ]; then printf 'x\t2026-12-07T01:00:00.0Z FAIL  7 something broke\n'
    elif [ -f "$F/view-$3.json" ]; then cat "$F/view-$3.json"
    else cat "$F/view.json"; fi ;;
  "issue comment") echo "$*" >> "$F/comments" ;;
  *) echo "fake gh: unknown $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$T/gh"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
blob() { python3 -c 'import hashlib,sys; d=open(sys.argv[1],"rb").read(); print(hashlib.sha1(b"blob %d\0"%len(d)+d).hexdigest())' "$1"; }
# remote = everything as it is now, except code.txt (old content) and an extra file
tree() {
  python3 - "$R" "$@" > "$F/tree.json" <<'PY'
import hashlib, json, os, sys
root, extra = sys.argv[1], sys.argv[2:]
t = []
for d, _, ns in os.walk(root):
    for n in ns:
        p = os.path.join(d, n); data = open(p, "rb").read()
        t.append({"path": os.path.relpath(p, root), "type": "blob",
                  "sha": hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()})
for e in extra:
    if e.startswith("old:"):
        for x in t:
            if x["path"] == e[4:]: x["sha"] = "0" * 40
    else:
        t.append({"path": e, "type": "blob", "sha": "1" * 40})
print(json.dumps({"tree": t}))
PY
}
S="python3 -I $R/tools/ship"

tree
out=$($S --plan 2>&1); rc=$?
check "1 nothing changed: plan says 0, no tests" '[ $rc -eq 0 ] && [[ "$out" == *"changed: 0 file(s), removed: 0"* && "$out" == *"tests: none"* ]]'
out=$($S "msg" 2>&1); rc=$?
check "2 nothing changed: nothing to ship, no push" '[ $rc -eq 0 ] && [[ "$out" == *"nothing to ship"* ]] && [ ! -e $F/pushed ]'

tree old:mod/a/code.txt gone.txt
out=$($S --plan 2>&1)
check "3 plan: changed + removed files, mapped test" '[[ "$out" == *"M mod/a/code.txt"* && "$out" == *"D gone.txt"* && "$out" == *"tests: mod/a/test.sh"* ]]'

touch "$F/testfail"
out=$($S "msg" 2>&1); rc=$?
check "4 local test fails: NOT pushed, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"NOT pushed"* ]] && [ ! -e $F/pushed ]'
rm -f "$F/testfail"

out=$($S "msg one" 2>&1); rc=$?
check "5 no CI run for the commit: loud, exit 3" '[ $rc -eq 3 ] && [[ "$out" == *"NO CI RUN for abcdef1"* ]] && grep -qx "msg one" $F/pushed'

echo '[{"databaseId": 7, "headSha": "abcdef1234567890", "workflowName": "tests"}]' > "$F/runs.json"
echo '{"status":"completed","conclusion":"success","jobs":[{"name":"a","conclusion":"success","databaseId":1},{"name":"b","conclusion":"skipped","databaseId":2}]}' > "$F/view.json"
out=$($S "msg" 2>&1); rc=$?
check "6 CI green: exit 0, summary" '[ $rc -eq 0 ] && [[ "$out" == *"CI abcdef1 tests: success (2/2 jobs ok)"* ]]'
printf '#!/bin/sh\necho "$*" >> "%s/board"; echo "#$2 -> $3"\n' "$F" > "$T/board"; chmod +x "$T/board"
out=$(BOARD_CMD=$T/board $S "tweak x: done #12 and Done #3, see #9" 2>&1); rc=$?
check "6b green + done #N: those cards to Done with a commit comment, not #9" '[ $rc -eq 0 ] && [ "$(cat $F/board)" = "$(printf "move 3 Done\nmove 12 Done")" ] && grep -q "issue comment 12 -R OWNER/REPO --body \[claude\] Done in https://github.com/OWNER/REPO/commit/abcdef1234567890" $F/comments && [[ "$out" == *"#12 -> Done"* ]]'
out=$(BOARD_CMD=$T/nosuchboard $S "done #4" 2>&1); rc=$?
check "6c board missing: warned, still exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"cards not moved: #4"* ]]'

echo '[{"databaseId": 7, "headSha": "abcdef1234567890", "workflowName": "tests"}, {"databaseId": 8, "headSha": "abcdef1234567890", "workflowName": "scan"}]' > "$F/runs.json"
echo '{"status":"completed","conclusion":"failure","jobs":[{"name":"scan","conclusion":"failure","databaseId":3}]}' > "$F/view-8.json"
out=$(BOARD_CMD='' $S "msg" 2>&1); rc=$?
check "6d two workflows, second red: exit 1, both reported" '[ $rc -eq 1 ] && [[ "$out" == *"CI abcdef1 tests: success"* && "$out" == *"CI abcdef1 scan: failure"* && "$out" == *"FAILED job: scan"* ]]'
rm -f "$F/view-8.json"; echo '[{"databaseId": 7, "headSha": "abcdef1234567890", "workflowName": "tests"}]' > "$F/runs.json"
echo '{"status":"completed","conclusion":"failure","jobs":[{"name":"ssh (alpine)","conclusion":"failure","databaseId":9}]}' > "$F/view.json"
out=$($S "msg" 2>&1); rc=$?
check "7 CI red: exit 1, failed job and FAIL line shown" '[ $rc -eq 1 ] && [[ "$out" == *"FAILED job: ssh (alpine)"* && "$out" == *"FAIL  7 something broke"* ]]'
rm -f "$F/board"; out=$(BOARD_CMD=$T/board $S "done #5" 2>&1)
check "7b CI red + done #N: no card moved" '[ ! -e $F/board ]'

out=$($S 2>&1); rc=$?
check "8 no args: help, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"tools/ship"* ]]'
out=$($S -m "msg" 2>&1); rc=$?
check "8b unknown option (-m): exit 2, nothing pushed" '[ $rc -eq 2 ] && [[ "$out" == *"unknown option -m"* ]]'

n0=$(wc -l < "$F/pushed"); echo "now on mybox-77" > "$R/mod/a/code.txt"  # test-only fake hostname
out=$($S "msg" 2>&1); rc=$?
check "9 private data in a file: NOT pushed, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"private data or secrets found: NOT pushed"* ]] && [ "$(wc -l < "$F/pushed")" = "$n0" ]'
echo "v2" > "$R/mod/a/code.txt"; mv "$R/tools/scan-for-private-data.py" "$T/scan.py"
out=$($S "msg" 2>&1); rc=$?
check "10 scanner missing: NOT pushed (never skipped silently)" '[ $rc -eq 1 ] && [[ "$out" == *"must run"* ]] && [ "$(wc -l < "$F/pushed")" = "$n0" ]'
mv "$T/scan.py" "$R/tools/scan-for-private-data.py"
# plan gate (privacy review, wiki/plans/pii-scan-ci.md part 3)
export SHIP_REQUIRE_PLAN=1
n1=$(wc -l < "$F/pushed"); rm -f "$SHIP_PLAN_FILE"
out=$($S "msg" 2>&1); rc=$?
check "11 no plan: NOT pushed" '[ $rc -eq 1 ] && [[ "$out" == *"no fresh plan"* ]] && [ "$(wc -l < "$F/pushed")" = "$n1" ]'
out=$($S --plan 2>&1)
check "12 --plan saves the change list for the review" 'head -n 1 "$SHIP_PLAN_FILE" | grep -q "^ship plan [0-9]* [0-9a-f]\{40\}$" && grep -qx "M mod/a/code.txt" "$SHIP_PLAN_FILE" && [[ "$out" == *"plan saved"* ]]'
echo "v3" > "$R/mod/a/code.txt"
out=$($S "msg" 2>&1); rc=$?
check "13 edited after the plan: NOT pushed" '[ $rc -eq 1 ] && [[ "$out" == *"no fresh plan"* ]] && [ "$(wc -l < "$F/pushed")" = "$n1" ]'
$S --plan >/dev/null; sed -i "1s/^ship plan [0-9]*/ship plan 1000/" "$SHIP_PLAN_FILE"
out=$($S "msg" 2>&1); rc=$?
check "14 plan older than 30 min: NOT pushed" '[ $rc -eq 1 ] && [[ "$out" == *"no fresh plan"* ]] && [ "$(wc -l < "$F/pushed")" = "$n1" ]'
$S --plan >/dev/null
out=$($S "msg two" 2>&1); rc=$?
check "15 fresh plan for exactly these changes: pushed" 'grep -qx "msg two" "$F/pushed"'
echo '[{"state":"disabled_manually"},{"state":"disabled_manually"}]' > "$F/wf.json"; rm -f "$F/runs.json"
echo "change 3" >> "$R/code.txt"; $S --plan >/dev/null 2>&1
out=$($S "msg three" 2>&1); rc=$?
check "16 all workflows disabled: pushed, CI skipped with a note, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"CI off"* ]] && grep -qx "msg three" "$F/pushed"'
echo '[{"state":"disabled_manually"},{"state":"active"}]' > "$F/wf.json"
echo "change 4" >> "$R/code.txt"; $S --plan >/dev/null 2>&1
out=$($S "msg four" 2>&1); rc=$?
check "17 one workflow active, no run: NO CI RUN, exit 3" '[ $rc -eq 3 ] && [[ "$out" == *"NO CI RUN"* ]]'
rm -f "$F/wf.json"
# public copy (wiki/plans/public-repo.md)
echo '[{"state":"disabled_manually"}]' > "$F/wf.json"; rm -f "$F/pushargs"
echo "change 5" >> "$R/code.txt"; $S --plan >/dev/null 2>&1
out=$(SHIP_PUBLIC_REPO=OWNER/PUB $S "msg five" 2>&1); rc=$?
check "P1 public repo set: ONLY the public repo is pushed (decisions 0025/0026)" '[ $rc -eq 0 ] && [ "$(cut -d" " -f1 "$F/pushargs" | tr "\n" " ")" = "OWNER/PUB " ] && [[ "$out" == *"public OWNER/PUB: pushed"* ]]'
check "P4 changes are measured against the public repo" 'tail -n 1 "$F/treeq" | grep -q "repos/OWNER/PUB/"'
rm -f "$F/pushargs"; echo "change 6" >> "$R/code.txt"; $S --plan >/dev/null 2>&1
out=$(SHIP_PUBLIC_REPO=OWNER/PUB $S "tweak for mybox-77" 2>&1); rc=$?  # test-only fake hostname
check "P2 deny-listed value in the message: NOT pushed anywhere" '[ $rc -eq 1 ] && [[ "$out" == *"would be public"* ]] && [ ! -e "$F/pushargs" ]'
out=$(SHIP_PUBLIC_REPO=OWNER/BAD $S "msg six" 2>&1); rc=$?
check "P3 public push fails: loud, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"PUBLIC push failed"* ]]'
echo "change 7" >> "$R/code.txt"; $S --plan >/dev/null 2>&1; rm -f "$F/comments" "$F/board"
printf '#!/bin/sh\necho "$*" >> "%s/board"; echo "#$2 -> Done"\n' "$T" > "$T/board2"; chmod +x "$T/board2"
out=$(SHIP_PUBLIC_REPO=OWNER/PUB BOARD_CMD=$T/board2 $S "tweak: done #21" 2>&1); rc=$?
check "P5 done #N with public repo: card comment in the comms repo links the PUBLIC commit" '[ $rc -eq 0 ] && grep -q "issue comment 21 -R OWNER/REPO --body \[claude\] Done in https://github.com/OWNER/PUB/commit/" "$F/comments"'
# A file edited while ship runs (after plan + scan, before push): never pushed unreviewed.
echo "change 8" >> "$R/mod/a/code.txt"; $S --plan >/dev/null 2>&1; rm -f "$F/pushargs"; touch "$F/editduring"
out=$(SHIP_PUBLIC_REPO=OWNER/PUB $S "msg eight" 2>&1); rc=$?
check "P6 file changed during the run: NOT pushed, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"changed while shipping"* ]] && [ ! -e "$F/pushargs" ]'
rm -f "$F/editduring" "$R/late.txt"
# Root cause gate (#128): fix/bug in the message needs an RCA line.
echo "change r" >> "$R/code.txt"; $S --plan >/dev/null 2>&1
n2=$(wc -l < "$F/pushed")
out=$($S "fix the thing" 2>&1); rc=$?
check "R1 fix without RCA: NOT pushed" '[ $rc -eq 1 ] && [[ "$out" == *"no \"RCA:"* ]] && [ "$(wc -l < "$F/pushed")" = "$n2" ]'
out=$($S "Bug: x. RCA: wiki/rca/0001-nope.md" 2>&1); rc=$?
check "R2 RCA file missing: NOT pushed" '[ $rc -eq 1 ] && [[ "$out" == *"does not exist"* ]] && [ "$(wc -l < "$F/pushed")" = "$n2" ]'
out=$($S "fixed typo RCA: none" 2>&1); rc=$?
check "R3 RCA none without reason: NOT pushed" '[ $rc -eq 1 ] && [[ "$out" == *"needs a reason"* ]] && [ "$(wc -l < "$F/pushed")" = "$n2" ]'
out=$($S "fixed typo RCA: none typo in a comment" 2>&1); rc=$?
check "R4 RCA none with reason: pushed" '[ $rc -eq 0 ] && grep -qx "fixed typo RCA: none typo in a comment" "$F/pushed"'
mkdir -p "$R/wiki/rca"; echo "# rca" > "$R/wiki/rca/0001-x.md"; $S --plan >/dev/null 2>&1
out=$($S "fix y RCA: wiki/rca/0001-x.md" 2>&1); rc=$?
check "R5 RCA file exists: pushed" '[ $rc -eq 0 ] && grep -qx "fix y RCA: wiki/rca/0001-x.md" "$F/pushed"'
echo "change r2" >> "$R/code.txt"; $S --plan >/dev/null 2>&1
out=$($S "add a fixture and prefix" 2>&1); rc=$?
check "R6 fixture/prefix are not bug words: pushed" '[ $rc -eq 0 ] && grep -qx "add a fixture and prefix" "$F/pushed"'
# Edit that lands DURING the push (after the guard): the push reads
# a snapshot, so it uploads the planned bytes only (RCA 0005).
echo "change s" >> "$R/mod/a/code.txt"; $S --plan >/dev/null 2>&1
want=$(cat "$R/mod/a/code.txt"); touch "$F/editinpush"
out=$($S "msg snap" 2>&1); rc=$?
rm -f "$F/editinpush"
check "S1 push reads a snapshot, not the live tree" '[ $rc -eq 0 ] && [ "$(cat "$F/pushsrc")" != "$R" ] && [ "$(cat "$F/pushcode")" = "$want" ]'
check "S2 file added during the push: not uploaded" '! grep -qx late2.txt "$F/pushlist" && grep -qx mod/a/code.txt "$F/pushlist"'
check "S3 snapshot removed afterwards" '[ ! -e "$(cat "$F/pushsrc")" ]'
rm -f "$R/late2.txt"
rm -f "$F/wf.json"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
