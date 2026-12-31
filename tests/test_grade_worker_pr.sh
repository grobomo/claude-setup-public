#!/bin/sh
# shellcheck disable=SC2015  # ok() never fails
# shellcheck disable=SC2016  # literal backticks in PR-body fixtures
# Tests for tools/grade-worker-pr (#239). Offline: fixtures for the
# diff, PR body and file list. A good PR must score 10/10; each broken
# rule must lower the score and name the rule.
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/tools/grade-worker-pr}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
F='```'
good() {
  cat > "$T/diff" <<EOF
diff --git a/wiki/lessons.md b/wiki/lessons.md
--- a/wiki/lessons.md
+++ b/wiki/lessons.md
@@ -1,2 +1,5 @@
 # Lessons
+Lesson: test it.
+$F
+echo short
+$F
diff --git a/tests/test_x.sh b/tests/test_x.sh
--- a/tests/test_x.sh
+++ b/tests/test_x.sh
@@ -1 +1,2 @@
 x
+y
EOF
  printf 'wiki/lessons.md\ntests/test_x.sh\n' > "$T/files"
  echo "Mutation test: removed the fix, test failed. Source: https://example.org/doc" > "$T/body"
}
run() { out=$(python3 "$G" --diff "$T/diff" --body "$T/body" --files "$T/files"); rc=$?; }
good; run
[ $rc = 0 ] && echo "$out" | grep -q '^grade 10/10' && ok "good PR -> 10/10" || no "good ($rc: $out)"
good; sed -i 's/^+y$/+caf\xc3\xa9/' "$T/diff"; run
[ $rc = 1 ] && echo "$out" | grep -q '^grade 9/10' && echo "$out" | grep -q 'ascii FAIL' && ok "non-ASCII -> lower" || no "ascii ($rc: $out)"
good; sed -i "s/^+echo short$/+$(printf 'x%.0s' $(seq 39))/" "$T/diff"; run
echo "$out" | grep -q 'width FAIL' && ok "39-col code line -> width FAIL" || no "width ($out)"
good; sed -i 's/^+y$/+'"$(printf 'x%.0s' $(seq 60))"'/' "$T/diff"; run
echo "$out" | grep -q 'width ok' && ok "long line outside fence ok" || no "outside fence ($out)"
good; printf 'wiki/x.md\ntools/x.sh\n' > "$T/files"; run
echo "$out" | grep -q 'tests FAIL' && echo "$out" | grep -q 'lesson FAIL' && ok "no tests/lesson -> FAIL" || no "files ($out)"
# #3231: only .md files -> tests ok, docs only; else graded as before
good; echo "wiki/plans/x.md" > "$T/files"; run
echo "$out" | grep -q 'tests ok' && echo "$out" | grep -q '^  tests: docs only' && ok "only a wiki .md -> tests ok, docs only" || no "docs only ($out)"
good; printf 'tools/x.py\nwiki/x.md\n' > "$T/files"; run
echo "$out" | grep -q 'tests FAIL' && ! echo "$out" | grep -q 'docs only' && ok "tools file + .md, no test -> tests FAIL" || no "tools+md ($out)"
good; echo "tools/x.sh" > "$T/files"; run
echo "$out" | grep -q 'tests FAIL' && ok "only a .sh outside tests -> tests FAIL" || no "sh only ($out)"
good; echo "Did it." > "$T/body"; run
echo "$out" | grep -q 'mutation FAIL' && echo "$out" | grep -q 'source FAIL' && ok "no mutation/source -> FAIL" || no "body ($out)"
good; seq 401 | sed 's/^/+/' >> "$T/diff"; run
echo "$out" | grep -q 'size FAIL' && ok "401 lines -> size FAIL" || no "size ($out)"
good; printf 'wiki/lessons.md\ntests/t.sh\n.github/workflows/ci.yml\ntools/scan-for-private-data.py\n' > "$T/files"; run
echo "$out" | grep -q '^needs main review.*\.github/workflows/ci.yml, tools/scan-for-private-data.py' && [ $rc = 0 ] && ok "CI/check change -> main review, exit kept" || no "guard ($rc $out)"
good; printf 'tests/t.sh\ntools/checker.py\nwiki/lessons.md\n' > "$T/files"; run
echo "$out" | grep -q 'needs main review' && no "guard false hit ($out)" || ok "other files -> no review line"
good; printf 'wiki/lessons/300-x.md\ntests/t.sh\n' > "$T/files"; run
echo "$out" | grep -q 'lesson ok' && ok "wiki/lessons/300-x.md -> lesson ok" || no "lessons dir ($out)"
good; printf 'wiki/lessons/README.md\ntests/t.sh\n' > "$T/files"; run
echo "$out" | grep -q 'lesson FAIL' && ok "lessons README alone -> lesson FAIL" || no "lessons README ($out)"
good; printf 'tools/x.py\ntests/t.sh\n' > "$T/files"; run
echo "$out" | grep -q 'lesson FAIL' && ok "code only -> lesson FAIL" || no "code only ($out)"
# #635: an explicit waiver line passes lesson and source
good; printf 'tests/t.sh\n' > "$T/files"; printf 'Mutation: broke it.\nLesson/source: none because wording-only fix.\n' > "$T/body"; run
echo "$out" | grep -q 'lesson ok' && echo "$out" | grep -q 'source ok' && ok "Lesson/source: none because -> both ok" || no "waiver ($out)"
good; printf 'tests/t.sh\n' > "$T/files"; printf 'Mutation: broke it.\nLesson: none because x\n' > "$T/body"; run
echo "$out" | grep -q 'lesson ok' && echo "$out" | grep -q 'source FAIL' && ok "Lesson waiver alone leaves source FAIL" || no "lesson-only waiver ($out)"
good; printf 'tests/t.sh\n' > "$T/files"; printf 'Mutation: broke it.\nLesson/source: none\n' > "$T/body"; run
echo "$out" | grep -q 'lesson FAIL' && echo "$out" | grep -q 'source FAIL' && ok "waiver without a reason -> FAIL" || no "no-reason waiver ($out)"
good; printf 'tests/t.sh\n' > "$T/files"; printf 'Mutation: broke it.\nI wrote Lesson: none because x in prose\n' > "$T/body"; run
echo "$out" | grep -q 'lesson FAIL' && ok "waiver must start the line" || no "mid-line waiver ($out)"
# #692: bare #N is a source; "#" alone and headings are not
good; printf 'tests/t.sh\n' > "$T/files"; printf 'Mutation: broke it.\nSee card #123 for why.\n' > "$T/body"; run
echo "$out" | grep -q 'source ok' && ok "bare #123 -> source ok" || no "bare ref ($out)"
good; printf 'Mutation: broke it.\n# Title\nSee # and #x and a#1 here.\n' > "$T/body"; run
echo "$out" | grep -q 'source FAIL' && ok "# alone / heading -> source FAIL" || no "heading ($out)"
good; printf 'Mutation: broke it.\n' > "$T/body"; echo '+# see #45' >> "$T/diff"; run
echo "$out" | grep -q 'source ok' && ok "#45 in the diff -> source ok" || no "diff ref ($out)"
# #886: stat and counts. Fixture: tests/test_x.sh gets 3 check calls.
bodystat() { printf 'Mutation: broke it. See #886.\n wiki/lessons.md | 5 +++\n tests/test_x.sh | 2 +-\n' > "$T/body"; }
cdiff() { good; printf '+check a\n+  check b\n+check c\n' >> "$T/diff"; }
cdiff; bodystat; echo "3 passed" >> "$T/body"; run
echo "$out" | grep -q '^grade 10/10' && ok "full stat + 3 passed -> 10/10" || no "clean ($out)"
cdiff; bodystat; sed -i '/lessons.md |/d' "$T/body"; run
echo "$out" | grep -q 'stat: stat misses wiki/lessons.md' && ok "stat row missing a file -> stat FAIL" || no "stat ($out)"
cdiff; bodystat; sed -i '/ | /d' "$T/body"; echo "3 files changed" > "$T/b2"; cat "$T/b2" >> "$T/body"; run
echo "$out" | grep -q 'stat FAIL' && ok "'3 files changed' vs 2 files -> stat FAIL" || no "stat sum ($out)"
cdiff; bodystat; sed -i 's#wiki/lessons.md#.../lessons.md#' "$T/body"; run
echo "$out" | grep -q 'stat ok' && ok "git-abbreviated path ok" || no "abbrev ($out)"
# #1107: a rename row "wiki/{a => b}/x" names the new path
cdiff; bodystat; sed -i "s#tests/test_x.sh | 2 +-#{old => tests}/test_x.sh | 2 +-#" "$T/body"; run
echo "$out" | grep -q "stat ok" && ok "rename row {old => new} ok (#1107)" || no "rename ($out)"
cdiff; bodystat; sed -i "s#tests/test_x.sh | 2 +-#tests/test_x.sh | Bin 0 -> 5 bytes#" "$T/body"; run
echo "$out" | grep -q "stat ok" && ok "binary stat row (Bin) counts as a row (#950)" || no "bin row ($out)"
cdiff; bodystat; echo "test_x.sh: 2 passed" >> "$T/body"; run
echo "$out" | grep -q 'counts: test_x.sh: body claims 2, found 3' && ok "claim 2 < 3 checks -> counts FAIL" || no "counts ($out)"
cdiff; bodystat; echo "4 checks pass" >> "$T/body"; run
echo "$out" | grep -q 'counts ok' && ok "claim above found -> counts ok" || no "counts high ($out)"
for t in "bypass 2" "check 1 of the card" "see check #12"; do
cdiff; bodystat; echo "tests/test_x.sh: $t" >> "$T/body"; run
echo "$out" | grep -q 'counts ok' && ok "'$t' is no claim -> counts ok" || no "loose ($t: $out)"
done
good; bodystat; echo "1 passed" >> "$T/body"; run
echo "$out" | grep -q 'counts ok' && ok "no check helper -> counts skipped" || no "skip ($out)"
# #1515: "PASS  R0 x" is no claim; mutation output is no claim; real claims still count
cdiff; bodystat; printf 'PASS  R0 the add ran\nPASS  R1 the sub ran\n' >> "$T/body"; run
echo "$out" | grep -q 'counts ok' && ok "'PASS  R0 x' is no claim (#1515)" || no "R0 ($out)"
cdiff; bodystat; echo "passed: 3" >> "$T/body"; run
echo "$out" | grep -q 'counts ok' && ok "'passed: 3' vs 3 checks -> counts ok" || no "passed 3 ($out)"
cdiff; bodystat; echo "passed 2" >> "$T/body"; run
echo "$out" | grep -q 'counts FAIL' && ok "'passed 2' vs 3 checks -> counts FAIL" || no "passed 2 ($out)"
cdiff; bodystat; printf '## Mutation result\n\nmutant run: passed 2 failed 1\n\n## Next\n' >> "$T/body"; run
echo "$out" | grep -q 'counts ok' && ok "mutation section 'passed 2 failed 1' ignored" || no "mutation ($out)"
cdiff; bodystat; printf '## Mutation result\npassed 2\n## Tests\npassed 2\n' >> "$T/body"; run
echo "$out" | grep -q 'counts FAIL' && ok "claim after the mutation section still counts" || no "after mut ($out)"
M3="$T/mut3"; sed 's/\[ \\t:=\]{0,3}(\\d+)/\\D{0,3}(\\d+)/' "$G" > "$M3"
cdiff; bodystat; printf 'PASS  R0 the add ran\n' >> "$T/body"
out=$(python3 "$M3" --diff "$T/diff" --body "$T/body" --files "$T/files"); echo "$out" | grep -q 'counts FAIL' && ok "mutant: old regex -> R0 test catches" || no "R0 mutant survived"
# mutants: each check disabled must break its test
M="$T/mut"; sed 's/^        ("stat", not sp, sp),$/        ("stat", True, sp),/' "$G" > "$M"
cdiff; bodystat; sed -i '/lessons.md |/d' "$T/body"
out=$(python3 "$M" --diff "$T/diff" --body "$T/body" --files "$T/files"); echo "$out" | grep -q 'stat FAIL' && no "stat mutant survived" || ok "mutant: stat disabled -> caught"
M2="$T/mut2"; sed 's/^        ("counts", not cp, cp),$/        ("counts", True, cp),/' "$G" > "$M2"
cdiff; bodystat; echo "2 passed" >> "$T/body"
out=$(python3 "$M2" --diff "$T/diff" --body "$T/body" --files "$T/files"); echo "$out" | grep -q 'counts FAIL' && no "counts mutant survived" || ok "mutant: counts disabled -> caught"
# #934: a new lesson file must start with "# Lesson: "
ldiff() { good; printf 'diff --git a/wiki/lessons/9-x.md b/wiki/lessons/9-x.md\nnew file mode 100644\n--- /dev/null\n+++ b/wiki/lessons/9-x.md\n@@ -0,0 +1,2 @@\n+%s\n+Text.\n' "$1" >> "$T/diff"; printf 'wiki/lessons/9-x.md\ntests/t.sh\n' > "$T/files"; }
ldiff '# Lesson: it works (#9)'; run
echo "$out" | grep -q 'lesson ok' && ok "new lesson '# Lesson:' title -> lesson ok" || no "title ok ($out)"
ldiff '# 930: it works'; run
echo "$out" | grep -q 'lesson FAIL' && echo "$out" | grep -q '# Lesson:' && ok "new lesson '# 930:' title -> lesson FAIL" || no "title bad ($out)"
M6="$T/mut6"; sed 's/ and not titles and/ and/' "$G" > "$M6"; cmp -s "$G" "$M6" && no "title mutant not applied"
out=$(python3 "$M6" --diff "$T/diff" --body "$T/body" --files "$T/files"); echo "$out" | grep -q 'lesson FAIL' && no "title mutant survived" || ok "mutant: title check dropped -> caught"
# #2113: a new lesson needs a body after the title and Topics line
bdiff() { good; printf 'diff --git a/wiki/lessons/9-x.md b/wiki/lessons/9-x.md\nnew file mode 100644\n--- /dev/null\n+++ b/wiki/lessons/9-x.md\n@@ -0,0 +1,3 @@\n+# Lesson: it works (#9)\n+Topics: testing\n%s' "$1" >> "$T/diff"; printf 'wiki/lessons/9-x.md\ntests/t.sh\n' > "$T/files"; }
bdiff ''; run
echo "$out" | grep -q 'lesson FAIL' && echo "$out" | grep -q 'add the story' && ok "lesson title+Topics only -> lesson FAIL" || no "bare lesson ($out)"
bdiff '+Story.\n'; run
echo "$out" | grep -q 'lesson ok' && ok "lesson with one body line -> lesson ok" || no "body lesson ($out)"
M7="$T/mut7"; sed 's/ and not titles and not bare,/ and not titles,/' "$G" > "$M7"; cmp -s "$G" "$M7" && no "bare mutant not applied"
bdiff ''; out=$(python3 "$M7" --diff "$T/diff" --body "$T/body" --files "$T/files"); echo "$out" | grep -q 'lesson FAIL' && no "bare mutant survived" || ok "mutant: body check dropped -> caught"
# preflight (#923): real git repo, draft body refused without lesson/source
R="$T/repo"; mkdir "$R"; (cd "$R" && git init -q -b main && git config user.email a@b && git config user.name n \
  && echo x > a && git add a && git commit -qm base && git branch origin/main 2>/dev/null; git checkout -qb w \
  && mkdir tests && echo 'check a' > tests/test_a.sh && git add tests && git commit -qm w)
pre() { out=$(cd "$R" && python3 "$1" --preflight "$T/pb" main 2>&1); rc=$?; }
echo "Mutation test: broke it. Did it." > "$T/pb"; pre "$G"
[ $rc = 1 ] && echo "$out" | grep -q 'lesson:' && echo "$out" | grep -q 'source:' && echo "$out" | grep -q '^REFUSED' && ok "preflight: no lesson/source -> refused" || no "preflight refuse ($rc: $out)"
printf 'Mutation test: broke it.\nLesson: none because small.\nSource: none because small.\n' > "$T/pb"; pre "$G"
[ $rc = 0 ] && ! echo "$out" | grep -q REFUSED && ok "preflight: waiver lines -> passes" || no "preflight waiver ($rc: $out)"
M3="$T/mut3"; sed 's/^MUST_PASS = .*/MUST_PASS = ()/' "$G" > "$M3"
echo "Did it." > "$T/pb"; pre "$M3"
[ $rc = 1 ] && no "preflight mutant survived" || ok "mutant: MUST_PASS emptied -> caught"
M4="$T/mut4"; sed 's/none because/none becaus/' "$G" > "$M4"
printf 'Lesson: none because small.\nSource: none because small.\n' > "$T/pb"; pre "$M4"
[ $rc = 1 ] && ok "mutant: waiver regex broken -> caught" || no "regex mutant survived"
# fix-stat (#926): the body's stat block is rewritten from git
fx() { out=$(cd "$R" && python3 "$1" --fix-stat "$T/pb" main 2>&1); rc=$?; }
stale() { printf 'Plan.\n| a | 1 |\n## git diff --stat\n%s\n tests/old.sh | 1 +\n 1 file changed, 1 insertion(+)\n%s\n## How to test\n1. x\n' "$F" "$F" > "$T/pb"; }
stale; fx "$G"
[ $rc = 0 ] && grep -q '^ tests/test_a.sh | 1 +$' "$T/pb" && ! grep -q old.sh "$T/pb" && [ "$(grep -c "^$F" "$T/pb")" = 2 ] && grep -q '^| a | 1 |$' "$T/pb" && tail -1 "$T/pb" | grep -q '^1. x$' && ok "fix-stat: stale block rewritten in place" || no "fix-stat stale ($rc: $out; $(cat "$T/pb"))"
printf 'Rows (` x | Bin`) and a | 3 rows here.\nSee path | 3 rows for one.\n\n## How to test\n1. x\n' > "$T/pb"; fx "$G"
h=$(grep -n '^## git diff --stat' "$T/pb" | cut -d: -f1); t=$(grep -n '^## How to test' "$T/pb" | cut -d: -f1)
[ $rc = 0 ] && [ -n "$h" ] && [ "$h" -lt "$t" ] && grep -q 'tests/test_a.sh |' "$T/pb" && grep -q '^Rows (` x | Bin`) and a | 3 rows here.$' "$T/pb" && grep -q '^See path | 3 rows for one.$' "$T/pb" && ok "fix-stat: prose kept, block added before How to test" || no "fix-stat missing ($rc: $(cat "$T/pb"))"
printf 'Plan.\n' > "$T/pb"; fx "$G"
tail -2 "$T/pb" | head -1 | grep -q 'file changed' && tail -1 "$T/pb" | grep -q "^$F$" && ok "fix-stat: no How to test -> block at the end" || no "fix-stat append ($(cat "$T/pb"))"
fx "$G"; [ "$(grep -c '^## git diff --stat' "$T/pb")" = 1 ] && ok "fix-stat: second run keeps one block" || no "fix-stat twice ($(cat "$T/pb"))"
# #3178: a lone STAT line is replaced by the stat in place
lone() { printf '## Diff\n\n  STAT \n\n## How to test\n1. x\n' > "$T/pb"; }
lone; fx "$G"
[ $rc = 0 ] && ! grep -q 'STAT' "$T/pb" && [ "$(grep -c 'file changed' "$T/pb")" = 1 ] && ! grep -q '^## git diff --stat' "$T/pb" && tail -1 "$T/pb" | grep -q '^1. x$' && ok "fix-stat: lone STAT line -> stat in its place" || no "fix-stat lone STAT ($rc: $(cat "$T/pb"))"
cp "$T/pb" "$T/pb1"; fx "$G"; cmp -s "$T/pb" "$T/pb1" && ok "fix-stat: lone STAT, second run same body" || no "fix-stat lone twice ($(cat "$T/pb"))"
printf '## Diff\n```\nSTAT\n```\n' > "$T/pb"; fx "$G"
[ "$(grep -c '^```$' "$T/pb")" = 2 ] && grep -q 'file changed' "$T/pb" && ok "fix-stat: fenced STAT -> no double fence" || no "fix-stat fenced STAT ($(cat "$T/pb"))"
# #3205: (stat), a fenced "git diff --stat" line, a closed block above STAT
printf '## Diff\n```\ngit diff --stat\n```\n' > "$T/pb"; fx "$G"
[ "$(grep -c '^```$' "$T/pb")" = 2 ] && [ "$(grep -c 'file changed' "$T/pb")" = 1 ] && ! grep -q 'git diff --stat' "$T/pb" && ok "fix-stat: fenced git diff --stat line -> inside that fence" || no "fix-stat fenced gds ($(cat "$T/pb"))"
printf '## Diff\n\n(stat)\n\n## How to test\n1. x\n' > "$T/pb"; fx "$G"
[ "$(grep -c '^```$' "$T/pb")" = 2 ] && ! grep -q '(stat)' "$T/pb" && ! grep -q '^## git diff --stat' "$T/pb" && [ "$(grep -c 'file changed' "$T/pb")" = 1 ] && ok "fix-stat: (stat) -> own fence, no added section" || no "fix-stat (stat) ($(cat "$T/pb"))"
printf '## Diff\n```\nold code\n```\nSTAT\n' > "$T/pb"; fx "$G"
[ "$(grep -c '^```$' "$T/pb")" = 4 ] && grep -q '^old code$' "$T/pb" && [ "$(grep -c 'file changed' "$T/pb")" = 1 ] && ok "fix-stat: closed block above STAT -> stat in its own fence" || no "fix-stat closed block ($(cat "$T/pb"))"
printf '## git diff --stat\n\n## How to test\n1. x\n' > "$T/pb"; fx "$G"
[ "$(grep -c 'file changed' "$T/pb")" = 1 ] && [ "$(grep -c '^```$' "$T/pb")" = 2 ] && ok "fix-stat: heading only -> stat block added as today" || no "fix-stat heading ($(cat "$T/pb"))"
printf 'Put the STAT here.\n\n## How to test\n1. x\n' > "$T/pb"; fx "$G"
grep -q '^Put the STAT here.$' "$T/pb" && [ "$(grep -c '^## git diff --stat' "$T/pb")" = 1 ] && ok "fix-stat: STAT in a sentence -> section added" || no "fix-stat STAT prose ($(cat "$T/pb"))"
(cd "$R" && python3 "$G" --fix-stat "$T/pb" nosuchbase >/dev/null 2>&1); rc=$?
[ $rc = 2 ] && ok "fix-stat: bad base -> 2" || no "fix-stat bad base ($rc)"
waive() { printf 'Mutation: broke it.\nLesson: none because small.\nSource: none because small.\n' >> "$T/pb"; }
stale; waive; pre "$G"
[ $rc = 1 ] && echo "$out" | grep -q 'stat: stat misses tests/test_a.sh' && echo "$out" | grep -q 'hint:.*--fix-stat' && ok "preflight: stale stat -> refused with hint" || no "preflight stat ($rc: $out)"
fx "$G"; pre "$G"
[ $rc = 0 ] && ok "preflight: after fix-stat -> passes" || no "preflight after fix ($rc: $out)"
# #3758: preflight refuses a Live check line the CI lint refuses
stale; waive; fx "$G"; printf '\n## Live check:\ngrep -q "a b" tools/x\n' >> "$T/pb"; pre "$G"
[ $rc = 1 ] && echo "$out" | grep -q '^live: FAIL grep' && echo "$out" | grep -q '^REFUSED.*live' && ok "preflight: bad Live check line -> refused" || no "preflight live ($rc: $out)"
ln -s "$PWD/tools/run-live-checks" "$T/run-live-checks"; M7="$T/mut7"; sed 's/must.append("live")/pass/' "$G" > "$M7"
pre "$M7"; [ $rc = 0 ] && ok "mutant: live not must-pass -> caught" || no "live mutant survived"
M5="$T/mut5"; sed 's/fh.write(fix_stat(body, r.stdout))/fh.write(body)/' "$G" > "$M5"
stale; fx "$M5"; grep -q old.sh "$T/pb" && ok "mutant: rewrite skipped -> caught" || no "rewrite mutant survived"
M6="$T/mut6"; sed 's/^MUST_PASS = .*/MUST_PASS = ("lesson", "source")/' "$G" > "$M6"
stale; waive; pre "$M6"
[ $rc = 0 ] && ok "mutant: stat not must-pass -> caught" || no "must-pass mutant survived"
# #987: indented code blocks are width-checked too
L64=$(printf 'x%.0s' $(seq 60))
mdd() { # BODYLINES...: diff of one new .md, then the usual files
  { printf 'diff --git a/wiki/n.md b/wiki/n.md\n--- a/wiki/n.md\n+++ b/wiki/n.md\n@@ -0,0 +1,9 @@\n'
    printf '%s\n' "$@" | sed 's/^/+/'; } > "$T/diff"
  printf 'wiki/lessons.md\ntests/test_x.sh\n' > "$T/files"
  echo "Mutation test: x. Source: https://example.org/doc" > "$T/body"; run
}
mdd "Intro" "" "    $L64" "" "After"
echo "$out" | grep -q 'width FAIL' && ok "indented 64-col block -> width FAIL" || no "indented ($out)"
mdd "Intro" "" "    echo short" "    $L64" "" "After"
echo "$out" | grep -q 'width FAIL' && ok "long line later in indented block -> FAIL" || no "indented 2 ($out)"
mdd "Intro" "" "$F" "echo a" "$F" "" "After $L64"
echo "$out" | grep -q 'width ok' && ok "fenced and split, prose after -> ok" || no "fenced ($out)"
mdd "- item" "" "    $L64 continued" "" "Plain"
echo "$out" | grep -q 'width ok' && ok "list continuation -> not flagged" || no "list ($out)"
mdd "Intro" "    $L64"
echo "$out" | grep -q 'width ok' && ok "indent without blank before -> not flagged" || no "no blank ($out)"
mdd "Intro" "" "    code" "" "After $L64"
echo "$out" | grep -q 'width ok' && ok "prose after indented block -> ok" || no "after ($out)"
MI="$T/mutI"; sed 's/(fence or icode)/fence/' "$G" > "$MI"
mdd "Intro" "" "    $L64" "" "After"; out=$(python3 "$MI" --diff "$T/diff" --body "$T/body" --files "$T/files")
echo "$out" | grep -q 'width ok' && ok "mutant: indented check off -> caught" || no "indent mutant survived"
MJ="$T/mutJ"; sed 's/ and not in_list:/:/' "$G" > "$MJ"
mdd "- item" "" "    $L64 continued" "" "Plain"; out=$(python3 "$MJ" --diff "$T/diff" --body "$T/body" --files "$T/files")
echo "$out" | grep -q 'width FAIL' && ok "mutant: list guard off -> caught" || no "list mutant survived"
# #1982: a hunk that starts inside a fence reads the fence state
# from the new file (git show HEAD:path), so prose after it is prose
R="$T/repo"; mkdir -p "$R/wiki"; git -C "$R" init -q
printf '%s\n' "Intro" "$F" "echo a" "echo b" "$F" "After $L64" > "$R/wiki/n.md"
git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@example.org commit -qm x
hk() { # GRADER [CODELINE]: hunk from line 4 (inside the fence)
  printf 'diff --git a/wiki/n.md b/wiki/n.md\n--- a/wiki/n.md\n+++ b/wiki/n.md\n@@ -3,3 +4,3 @@\n+%s\n %s\n+After %s\n' "${2:-echo b}" "$F" "$L64" > "$T/diff"
  out=$(cd "$R" && python3 "$1" --diff "$T/diff" --body "$T/body" --files "$T/files")
}
hk "$G"
echo "$out" | grep -q 'width ok' && ok "hunk inside fence: prose after -> ok" || no "hunk fence ($out)"
hk "$G" "$L64"
echo "$out" | grep -q 'width FAIL' && ok "hunk inside fence: wide code -> FAIL" || no "hunk code ($out)"
MK="$T/mutK"; sed 's/^\( *\)fence = src is not None and .*/\1fence = False/' "$G" > "$MK"
hk "$MK"
echo "$out" | grep -q 'width FAIL' && ok "mutant: old hunk logic -> caught" || no "hunk mutant survived"
# #2326: PR mode reads the file at the PR head sha (stub gh)
SB="$T/bin"; mkdir -p "$SB"
cat > "$SB/gh" <<'EOS'
#!/bin/sh
case "$1 $2" in
"pr diff") cat "$GT/diff" ;;
"pr view") case "$*" in *headRefOid*) echo abc123 ;; *) cat "$GT/body" ;; esac ;;
"api -H") [ -n "$GH_FAIL" ] && exit 1
  case "$*" in *'?ref=abc123') cat "$GT/src" ;; *) exit 1 ;; esac ;;
*) exit 1 ;;
esac
EOS
chmod +x "$SB/gh"; cp "$R/wiki/n.md" "$T/src"
pm() { hk "$G"; out=$(GT=$T PATH="$SB:$PATH" REPO=o/r python3 "$1" 7); }
pm "$G"
echo "$out" | grep -q 'width ok' && ok "PR mode: hunk in fence -> ok" || no "PR fence ($out)"
GH_FAIL=1; export GH_FAIL; pm "$G"; unset GH_FAIL
echo "$out" | grep -q 'width FAIL' && ok "PR mode: read fails -> as before" || no "PR fail ($out)"
# size waiver (#1266)
big() { good; for i in $(seq 410); do echo "+l$i" >> "$T/diff"; done; }
big; run
echo "$out" | grep -q 'size FAIL' && ok "over limit, no line -> size FAIL" || no "size ($out)"
big; echo "Size: one unit because one table" >> "$T/body"; run
echo "$out" | grep -q 'size ok' && ok "over limit + reason -> size ok" || no "size reason ($out)"
big; echo "Size: one unit because" >> "$T/body"; run
echo "$out" | grep -q 'size FAIL' && ok "empty reason -> size FAIL" || no "size empty ($out)"
MS="$T/mutS"; sed 's/or bool(SIZE_WAIVER.search(body))/or False/' "$G" > "$MS"
big; echo "Size: one unit because one table" >> "$T/body"
out=$(python3 "$MS" --diff "$T/diff" --body "$T/body" --files "$T/files"); echo "$out" | grep -q 'size FAIL' && ok "mutant: waiver off -> caught" || no "size mutant survived"
python3 "$G" --bogus >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad arg -> 2" || no "bad arg ($rc)"
REPO='' HOME=$T python3 "$G" 7 >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "no repo -> 2" || no "no repo ($rc)"
exit $fail
