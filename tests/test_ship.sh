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
FH=mybox; FH=$FH-77  # fake host, split
export PII_DENYLIST=$FH HOME=$T/home  # test-only deny-list; never the real one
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
# fake systemctl: never the real user units (a real timer firing
# would make tests flaky; a real restart would hit live services).
# list-timers: $F/timers.json; list-units: $F/units.json; show U:
# $F/show-U; restart U: logged; is-active U: $F/state-U or active.
cat > "$T/systemctl" <<SC
#!/bin/sh
F=$T/f; shift
case "\$1" in
  list-timers) cat \$F/timers.json 2>/dev/null || echo "[]" ;;
  list-units) cat \$F/units.json 2>/dev/null || echo "[]" ;;
  show) cat "\$F/show-\$6" ;;
  restart) echo "\$2" >> \$F/restarts ;;
  is-active) cat "\$F/state-\$2" 2>/dev/null || echo active ;;
esac
SC
chmod +x "$T/systemctl"; export SYSTEMCTL=$T/systemctl
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "api repos/OWNER/REPO/git/trees/main?recursive=1"|"api repos/OWNER/PUB/git/trees/main?recursive=1"|"api repos/OWNER/BAD/git/trees/main?recursive=1") echo "$2" >> "$F/treeq"; cat "$F/tree.json" ;;
  "api repos/OWNER/"*"/git/blobs/"*)
    # old file text (#222); missing file = fetch fails
    [ "$4" = "Accept: application/vnd.github.raw+json" ] || exit 1
    cat "$F/blob-${2##*/}" 2>/dev/null || exit 1 ;;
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

n0=$(wc -l < "$F/pushed"); echo "now on $FH" > "$R/mod/a/code.txt"  # test-only fake hostname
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
out=$(SHIP_PUBLIC_REPO=OWNER/PUB $S "tweak for $FH" 2>&1); rc=$?  # test-only fake hostname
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
# Timer clash (0b): usage timer firing soon edits files mid-ship.
soon() { printf '[{"next":%s,"unit":"%s"}]' "$(( ($(date +%s) + $1) * 1000000 ))" "$2" > "$F/timers.json"; }
echo "change t" >> "$R/mod/a/code.txt"; n0=$(wc -l < "$F/pushed")
soon 300 claude-usage-report.timer
out=$($S --plan 2>&1); rc=$?
check "T1 plan + timer in 5 min: warns, plan still saved" '[ $rc -eq 0 ] && [[ "$out" == *"claude-usage-report.timer fires in 5 min"* && "$out" == *"plan saved"* ]]'
out=$($S "msg timer" 2>&1); rc=$?
check "T2 ship + timer in 5 min: refused, no tests, no push" '[ $rc -eq 1 ] && [[ "$out" == *"NOT shipped"* && "$out" != *"passed 1"* ]] && [ "$(wc -l < "$F/pushed")" = "$n0" ]'
soon 3600 claude-usage-report.timer
out=$($S "msg timer far" 2>&1); rc=$?
check "T3 timer in 60 min: ships" '[[ "$out" != *"NOT shipped"* ]] && grep -qx "msg timer far" "$F/pushed"'
echo "change t2" >> "$R/mod/a/code.txt"; $S --plan >/dev/null 2>&1
soon 300 other.timer
out=$($S "msg other timer" 2>&1); rc=$?
check "T4 unwatched timer soon: ships" '[[ "$out" != *"NOT shipped"* ]] && grep -qx "msg other timer" "$F/pushed"'
rm -f "$F/timers.json"
# Shellcheck (#156): CI's shellcheck lines run locally before push.
# Fake shellcheck: fails (SC2086 text) if a named file has BADQ.
mkdir -p "$R/.github/workflows" "$T/bin"
printf 'jobs:\n  x:\n    steps:\n      - run: shellcheck --version | head -n 2\n      - run: shellcheck mod/a/*.sh\n' > "$R/.github/workflows/ci.yml"
cat > "$T/bin/shellcheck" <<EOF
#!/bin/sh
echo "\$*" >> $T/f/scargs
[ "\$1" = --version ] && { [ ! -e $T/f/scver ] || echo "version: \$(cat $T/f/scver)"; exit 0; }
[ "\$1" = -f ] && shift 2
rc=0
for f in "\$@"; do
  grep -q BADQ "\$f" 2>/dev/null || continue
  echo "\$f:1:1: note: Double quote [SC2086]"; rc=1
done
exit \$rc
EOF
chmod +x "$T/bin/shellcheck"; export SHELLCHECK=$T/bin/shellcheck
echo "echo BADQ" > "$R/mod/a/new.sh"; n0=$(wc -l < "$F/pushed")
rm -f "$SHIP_PLAN_FILE"; out=$($S --plan 2>&1); rc=$?
check "SC0 bad .sh: --plan refuses, no plan saved" '[ $rc -eq 1 ] && [[ "$out" == *"no plan saved"* && "$out" == *SC2086* ]] && [ ! -e "$SHIP_PLAN_FILE" ]'
out=$($S "msg sc bad" 2>&1); rc=$?
check "SC1 bad .sh: no plan, so no push" '[ $rc -eq 1 ] && [[ "$out" == *"no fresh plan"* && "$out" != *"passed 1"* ]] && [ "$(wc -l < "$F/pushed")" = "$n0" ]'
check "SC2 runs CI line, skips --version" 'grep -q "mod/a/new.sh" "$F/scargs" && ! grep -q -- --version "$F/scargs"'
echo "echo fine" > "$R/mod/a/new.sh"
$S --plan >/dev/null 2>&1; out=$($S "msg sc good" 2>&1); rc=$?
check "SC3 clean .sh: ok line, ships" '[[ "$out" == *"ok   shellcheck: 1 CI line(s), 0 failed"* ]] && grep -qx "msg sc good" "$F/pushed"'
rm -f "$F/scargs"; echo "change sc" >> "$R/mod/a/code.txt"; echo "echo BADQ" > "$R/mod/a/new.sh"
tree old:mod/a/code.txt
$S --plan >/dev/null 2>&1; out=$($S "msg sc nosh" 2>&1); rc=$?
check "SC4 no .sh changed: shellcheck not run" '[ ! -e "$F/scargs" ] && grep -qx "msg sc nosh" "$F/pushed"'
echo "echo BADQ2" > "$R/mod/a/new.sh"
SHELLCHECK=$T/none $S --plan >/dev/null 2>&1; out=$(SHELLCHECK=$T/none $S "msg sc none" 2>&1); rc=$?
check "SC5 not installed: note, still ships" '[[ "$out" == *"shellcheck not installed"* ]] && grep -qx "msg sc none" "$F/pushed"'
# SC6: finding only in an unchanged file (a newer CI
# version may pass it): note, not a block.
echo "echo BADQ" > "$R/mod/a/old.sh"; echo "echo ok6" > "$R/mod/a/new.sh"
tree old:mod/a/new.sh
$S --plan >/dev/null 2>&1; out=$($S "msg sc other" 2>&1); rc=$?
check "SC6 finding in unchanged file: note, ships" '[[ "$out" == *"ok   shellcheck"* && "$out" == *"1 finding(s) in unchanged files"* ]] && grep -qx "msg sc other" "$F/pushed"'
# SC7-SC8 (#329): local shellcheck vs CI pin. The fake prints a
# version from f/scver; the pin is SC_VERSION in the installer.
printf 'SC_VERSION=0.10.0\n' > "$R/tools/install-shellcheck"
echo 0.10.0 > "$F/scver"; echo "echo ok7" > "$R/mod/a/new.sh"
out=$($S --plan 2>&1); rc=$?
check "SC7 same version as CI pin: ok line" '[ $rc -eq 0 ] && [[ "$out" == *"ok   shellcheck 0.10.0 = CI pin"* && "$out" != *WARN* ]]'
echo 0.11.0 > "$F/scver"; echo "echo ok8" > "$R/mod/a/new.sh"
out=$($S --plan 2>&1); rc=$?
check "SC8 version drift: --plan warns, still saves" '[ $rc -eq 0 ] && [[ "$out" == *"WARN shellcheck 0.11.0 here, CI pins 0.10.0"* && "$out" == *"plan saved"* ]]'
rm -f "$R/tools/install-shellcheck"
rm -rf "$R/.github" "$R/mod/a/new.sh" "$R/mod/a/old.sh"
# #188: status line + attempt count + self-review
printf 'import sys\nopen("%s/status","a").write(" ".join(sys.argv[1:])+"\\n")\n' "$F" > "$T/st"
export SHIP_STATUS_CMD=$T/st; AJ=$HOME/.local/state/claude-setup
echo "#188 change" >> "$R/mod/a/code.txt"; tree old:mod/a/code.txt
echo '[{"databaseId": 7, "headSha": "abcdef1234567890", "workflowName": "tests"}]' > "$F/runs.json"
echo '{"status":"completed","conclusion":"failure","jobs":[{"name":"a","conclusion":"failure","databaseId":1}]}' > "$F/view.json"
shipfail() { $S --plan >/dev/null 2>&1; out=$($S "tweak y #25" 2>&1); rc=$?; }
shipfail
check "A1 status while shipping, my task back after" '[ $rc -eq 1 ] && grep -q "^--hand #25: shipping, checks$" $F/status && grep -q "^--hand #25: shipping, CI 1/1$" $F/status && [ "$(tail -n 1 $F/status)" = --resume ]'
shipfail
check "A2 2nd attempt: count + last reason shown" 'grep -q "^--hand #25: shipping, checks, attempt 2 (after: CI tests)$" $F/status && [ ! -e $AJ/self-review-due.md ]'
shipfail
check "A3 3rd failure: self-review due" '[[ "$out" == *"SELF-REVIEW DUE: #25 failed 3"* ]] && grep -q "#25: ship failed 3 times (last: CI tests)" $AJ/self-review-due.md'
echo '{"status":"completed","conclusion":"success","jobs":[{"name":"a","conclusion":"success","databaseId":1}]}' > "$F/view.json"
$S --plan >/dev/null 2>&1; out=$($S "tweak y #25" 2>&1); rc=$?
check "A4 green resets the count" '[ $rc -eq 0 ] && grep -q "attempt 4" $F/status && ! grep -q "#25" $AJ/ship-attempts.json'
: > "$F/status"; $S --plan >/dev/null 2>&1; out=$($S "tweak no issue" 2>&1)
check "A5 no #N: no status, no count" '[ ! -s $F/status ]'
# #222: the privacy review reads only added lines
A=$T/plan-added.txt; Z=0000000000000000000000000000000000000000
printf 'keep1\nnew2\nkeep3\n' > "$R/mod/a/code.txt"
printf 'keep1\nkeep3\n' > "$F/blob-$Z"
tree old:mod/a/code.txt; echo "fresh" > "$R/mod/a/brand.txt"
$S --plan >/dev/null 2>&1
check "D1 changed file: only added line" 'grep -qx "== mod/a/code.txt" $A && grep -qx "2: new2" $A && ! grep -q keep $A'
check "D2 new file: all its lines" 'grep -qx "== mod/a/brand.txt" $A && grep -qx "1: fresh" $A'
rm -f "$F/blob-$Z"; $S --plan >/dev/null 2>&1
check "D3 blob fetch fails: whole file" 'grep -qx "1: keep1" $A && grep -qx "3: keep3" $A'
rm -f "$R/mod/a/brand.txt"
# ship restarts services that run changed module code (#236)
mkdir -p "$R/modules/web"; echo x > "$R/modules/web/app.py"
echo '[{"unit":"web.service"},{"unit":"me.service"},{"unit":"oth.service"}]' > "$F/units.json"
CG=/u.slice/app.slice
printf 'ExecStart={ argv[]=/usr/bin/python3 -I %s/modules/web/app.py ; }\nControlGroup=%s/web.service\n' "$R" "$CG" > "$F/show-web.service"
printf 'ExecStart={ argv[]=%s/modules/web/b.sh ; }\nControlGroup=%s/me.service\n' "$R" "$CG" > "$F/show-me.service"
printf 'ExecStart={ argv[]=%s/modules/webx/c.sh ; }\nControlGroup=%s/oth.service\n' "$R" "$CG" > "$F/show-oth.service"
export SHIP_OWN_CGROUP=$CG/me.service
$S --plan >/dev/null 2>&1; out=$($S "web tweak" 2>&1); rc=$?
check "R1 green: unit running changed module restarted, own unit and other module not" '[ $rc -eq 0 ] && [ "$(cat $F/restarts)" = web.service ] && [[ "$out" == *"web.service: restarted, active"* && "$out" == *"me.service: runs this ship, NOT restarted"* ]] && [[ "$out" != *oth.service* ]]'
rm -f "$F/restarts"; echo x2 > "$R/modules/web/app.py"; echo failed > "$F/state-web.service"
$S --plan >/dev/null 2>&1; out=$($S "web tweak 2" 2>&1)
check "R2 restarted but not active: says so" '[[ "$out" == *"web.service: restarted, NOT active"* ]]'
rm -f "$F/restarts" "$F/state-web.service"; echo x3 > "$R/modules/web/app.py"
echo '{"status":"completed","conclusion":"failure","jobs":[{"name":"a","conclusion":"failure","databaseId":1}]}' > "$F/view.json"
$S --plan >/dev/null 2>&1; out=$($S "web tweak 3" 2>&1)
check "R3 CI red: nothing restarted" '[ ! -e $F/restarts ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
