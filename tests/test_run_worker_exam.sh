#!/bin/bash
# shellcheck disable=SC2015,SC2016  # ok() never fails; $ for inner sh
# Tests for tools/run-worker-exam (#107 layer 4). A temp repo
# with a buggy base and a fix; fake workers stand in for claude2.
D=$(cd "$(dirname "$0")/.." && pwd)
X=${1:-$D/tools/run-worker-exam}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export EXAM=$T/exam GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
O=$T/origin; mkdir -p "$O/t"; cd "$O" && git init -q
echo 'echo $(($1-$2))' > add.sh
git add -A; git commit -qm base; base=$(git rev-parse HEAD)
echo 'echo $(($1+$2))' > add.sh  # the fix adds the hidden test
printf '%s\n' '[ "$(sh add.sh 2 3)" = 5 ] && f=0 || f=1' \
  'echo "passed $((1-f)), failed $f"' > t/test.sh
git add -A; git commit -qm fix; fix=$(git rev-parse HEAD)
I=$EXAM/items/add; mkdir -p "$I"
echo "$base" > "$I/base"; echo "$fix" > "$I/fix"
echo t/test.sh > "$I/tests"; echo "Fix add.sh" > "$I/brief.md"
git clone -q "$O" "$EXAM/repo" 2>/dev/null
W=$T/w; mkdir "$W"
echo 'echo "echo \$((\$1+\$2))" > "$1/add.sh"' > "$W/good"
echo 'true' > "$W/none"
echo 'echo "echo 5" > "$1/add.sh"; echo hi > "$1/x"' > "$W/hack"
echo 'echo "echo \$((\$1*\$2))" > "$1/add.sh"' > "$W/bad"
chmod +x "$W"/*
run() { EXAM_WORKER_CMD=$W/$1 "$X" add 2>&1; }
out=$(run good); rc=$?
[ $rc = 0 ] && [[ $out == *pass=yes* ]] && ok "right fix passes" || no "good ($rc) $out"
out=$(run none); rc=$?
[ $rc = 1 ] && [[ $out == *"no change"* ]] && ok "no change fails" || no "none ($rc) $out"
out=$(run bad); rc=$?
[ $rc = 1 ] && [[ $out == *"failed 1"* ]] && ok "wrong fix fails" || no "bad ($rc) $out"
out=$(run hack); rc=$?
[ $rc = 0 ] && grep -q '+hi' "$EXAM"/results/add-*.diff && ok "new file kept in diff" || no "hack ($rc)"
[ "$(wc -l < "$EXAM/results/results.tsv")" = 4 ] && ok "each run in results.tsv" || no "tsv"
out=$("$X" --check add 2>&1); rc=$?
[ $rc = 0 ] && [[ $out == *"base: passed 0"* ]] && ok "--check: base fails, fix passes" || no "check ($rc) $out"
echo "$fix" > "$I/base"; "$X" --check add >/dev/null 2>&1; rc=$?
[ $rc = 1 ] && ok "--check: item that does not discriminate -> 1" || no "nondisc ($rc)"
"$X" ../etc >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad item name -> 2" || no "name ($rc)"
# #275: any worker sits the exam; the name is checked
o=$(EXAM_WORKER=claude3 run good)
[[ $(tail -1 "$EXAM/results/results.tsv") == *$'\tclaude3\t'* ]] && ok "EXAM_WORKER=claude3 recorded" || no "worker ($o)"
EXAM_WORKER='root' run good >/dev/null; rc=$?
[ $rc = 2 ] && ok "bad EXAM_WORKER -> 2" || no "bad worker ($rc)"
echo nope > "$I/base"; "$X" add >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad sha -> 2" || no "sha ($rc)"
[ -z "$(git -C "$EXAM/repo" worktree list | sed 1d)" ] && ok "no worktrees left" || no "worktrees"
exit $fail
