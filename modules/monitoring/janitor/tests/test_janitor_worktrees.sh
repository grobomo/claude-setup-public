#!/bin/bash
# test_janitor_worktrees.sh: janitor worktree step (#4068).
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
J="$H/run-janitor.py"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2" >/dev/null 2>&1; then echo "ok   $1"
  else echo "FAIL $1"; fail=1; fi; }
G="git -c user.email=t@t -c user.name=t"
git init -q --bare "$T/remote.git"
R=$T/repo; git init -q "$R"; cd "$R" || exit 1
git remote add origin "$T/remote.git"
echo a >a; git add a; $G commit -qm one
git push -q origin HEAD:refs/heads/main
for n in clean dirty unpushed fresh; do
  git worktree add -q ".wt-$n" -b "b-$n"
done
git push -q origin b-clean b-dirty b-fresh
echo x >.wt-dirty/untracked.txt
echo y >.wt-unpushed/y; git -C .wt-unpushed add y
$G -C .wt-unpushed commit -qm local
old=$(date -d '-40 days' '+%Y%m%d%H%M')
touch -t "$old" .wt-clean .wt-dirty .wt-unpushed
: >"$T/roots.conf"
export JANITOR_STATE=$T/st JANITOR_REPO=$R JANITOR_DELETE_FLAG=$T/flag
run() { python3 -I "$J" --conf "$T/roots.conf" "$@"; }
run >"$T/dry"
t "dry run plans the clean one" "grep -q 'would worktree-remove: $R/.wt-clean' $T/dry"
t "dry run plans only that" "[ \$(grep -c 'would worktree-remove' $T/dry) = 1 ]"
t "dry run removes nothing" "[ -d .wt-clean ]"
run --apply >"$T/off"
t "flag off: clean kept" "[ -d .wt-clean ]"
t "flag off: logged" "grep -q 'deletes off' $T/st/log.jsonl"
touch "$T/flag"
run --apply >"$T/on"
t "flag on: clean removed" "[ ! -d .wt-clean ]"
t "dirty kept" "[ -d .wt-dirty ]"
t "dirty skip logged" "grep -q 'uncommitted or untracked' $T/st/log.jsonl"
t "unpushed kept" "[ -d .wt-unpushed ]"
t "unpushed skip logged" "grep -q 'unpushed' $T/st/log.jsonl"
t "fresh kept" "[ -d .wt-fresh ]"
exit $fail
