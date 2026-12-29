#!/bin/bash
# #4108: tools/repin-queue-steps re-pins a steps-file pin conflict and
# pushes; refuses (no push) when a conflict has a non-pin line, or is
# in another file, or when a test fails.
# shellcheck disable=SC2016,SC2034,SC1091
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export REPIN_LOG=$T/log
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
sha() { sha256sum "$1" | cut -d' ' -f1; }
# make_repo NAME: bare origin, main with a.txt b.txt and a steps file
make_repo() {
  git init -q --bare "$T/$1.git"
  git clone -q "$T/$1.git" "$T/$1" 2>/dev/null; cd "$T/$1" || exit 1
  git checkout -q -b main; mkdir -p wiki/queue
  echo a0 > a.txt; echo b0 > b.txt; echo c0 > c.txt
  printf 'title line\ngsu-file a.txt /opt/a %s\ngsu-file b.txt /opt/b %s\nend line\n' \
    "$(sha a.txt)" "$(sha b.txt)" > wiki/queue/9.steps
  git add -A; git commit -qm base; git push -q origin main
  git checkout -q -b pr
}
pin_ok() { # every pin line equals the file's sha
  local s d h f
  while read -r k s d h; do [ "$k" = gsu-file ] || continue
    [ "$(sha "$s")" = "$h" ] || return 1; done < wiki/queue/9.steps
}
export REPIN_PIN_TEST='bash -c "cd \$PWD; while read -r k s d h; do [ \$k = gsu-file ] || continue; [ \$(sha256sum \$s | cut -d\" \" -f1) = \$h ] || exit 1; done < wiki/queue/9.steps"'
export REPIN_MAPPED_TEST=true
export REPIN_REPO=
# case 1: both sides edit the same pin line
make_repo one; export REPIN_REPO=$T/one.git
echo a-pr > a.txt
sed -i "2s|.*|gsu-file a.txt /opt/a $(sha a.txt)|" wiki/queue/9.steps
git commit -qam pr; git push -q origin pr
git checkout -q main; echo b-main > b.txt
sed -i "3s|.*|gsu-file b.txt /opt/b $(sha b.txt)|" wiki/queue/9.steps
git commit -qam main; git push -q origin main
out=$("$R/tools/repin-queue-steps" pr 2>&1); rc=$?
ok "case1 exit 0 ($out)" '[ $rc = 0 ]'
git fetch -q origin; git checkout -q -B chk origin/pr
ok "case1 pins match files" 'pin_ok'
ok "case1 both sides' file edits kept" 'grep -q a-pr a.txt && grep -q b-main b.txt'
ok "case1 log line" 'grep -q "result=re-pinned and pushed" "$REPIN_LOG"'
# case 2: conflict hunk also has a non-pin line
make_repo two; export REPIN_REPO=$T/two.git
sed -i '1s|.*|title PR|;2s|.*|gsu-file a.txt /opt/a '"$(printf '%064d' 1)"'|' wiki/queue/9.steps
git commit -qam pr; git push -q origin pr
git checkout -q main
sed -i '1s|.*|title MAIN|;2s|.*|gsu-file a.txt /opt/a '"$(printf '%064d' 2)"'|' wiki/queue/9.steps
git commit -qam main; git push -q origin main
before=$(git rev-parse origin/pr)
out=$("$R/tools/repin-queue-steps" pr 2>&1); rc=$?
git fetch -q origin
ok "case2 refused, exit 1 ($out)" '[ $rc = 1 ]'
ok "case2 no push" '[ "$(git rev-parse origin/pr)" = "$before" ]'
# case 3: conflict in another file
make_repo three; export REPIN_REPO=$T/three.git
echo c-pr > c.txt; git commit -qam pr; git push -q origin pr
git checkout -q main; echo c-main > c.txt; git commit -qam main; git push -q origin main
out=$("$R/tools/repin-queue-steps" pr 2>&1); rc=$?
ok "case3 refused, exit 1 ($out)" '[ $rc = 1 ] && echo "$out" | grep -q "outside steps"'
# case 4: pin test fails -> no push
make_repo four; export REPIN_REPO=$T/four.git
sed -i "2s|.*|gsu-file a.txt /opt/a $(printf '%064d' 1)|" wiki/queue/9.steps
git commit -qam pr; git push -q origin pr
git checkout -q main; sed -i "2s|.*|gsu-file a.txt /opt/a $(printf '%064d' 2)|" wiki/queue/9.steps
git commit -qam main; git push -q origin main
before=$(git rev-parse origin/pr)
REPIN_PIN_TEST=false "$R/tools/repin-queue-steps" pr >/dev/null 2>&1; rc=$?
git fetch -q origin
ok "case4 failing test: exit 1, no push" '[ $rc = 1 ] && [ "$(git rev-parse origin/pr)" = "$before" ]'
echo "fails=$fails"; [ "$fails" = 0 ]
