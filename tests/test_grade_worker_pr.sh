#!/bin/sh
# shellcheck disable=SC2015  # ok() never fails
# Tests for tools/grade-worker-pr (#239). Offline: fixtures for the
# diff, PR body and file list. A good PR must score 7/7; each broken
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
[ $rc = 0 ] && echo "$out" | grep -q '^grade 7/7' && ok "good PR -> 7/7" || no "good ($rc: $out)"
good; sed -i 's/^+y$/+caf\xc3\xa9/' "$T/diff"; run
[ $rc = 1 ] && echo "$out" | grep -q '^grade 6/7' && echo "$out" | grep -q 'ascii FAIL' && ok "non-ASCII -> lower" || no "ascii ($rc: $out)"
good; sed -i "s/^+echo short$/+$(printf 'x%.0s' $(seq 39))/" "$T/diff"; run
echo "$out" | grep -q 'width FAIL' && ok "39-col code line -> width FAIL" || no "width ($out)"
good; sed -i 's/^+y$/+'"$(printf 'x%.0s' $(seq 60))"'/' "$T/diff"; run
echo "$out" | grep -q 'width ok' && ok "long line outside fence ok" || no "outside fence ($out)"
good; echo "wiki/x.md" > "$T/files"; run
echo "$out" | grep -q 'tests FAIL' && echo "$out" | grep -q 'lesson FAIL' && ok "no tests/lesson -> FAIL" || no "files ($out)"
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
python3 "$G" --bogus >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad arg -> 2" || no "bad arg ($rc)"
REPO='' HOME=$T python3 "$G" 7 >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "no repo -> 2" || no "no repo ($rc)"
exit $fail
