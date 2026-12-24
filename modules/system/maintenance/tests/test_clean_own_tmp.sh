#!/bin/sh
# Tests clean-own-tmp.sh (#1142) in a temp dir: fake old entries, a
# symlink to outside, a live cwd, a registered git worktree.
# Safe anywhere: changes nothing outside a temp dir.
# Usage: sh tests/test_clean_own_tmp.sh
# Checks are strings run by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
S=$(cd "$(dirname "$0")/.." && pwd)/clean-own-tmp.sh
T=$(mktemp -d)
pids=
trap '[ -z "$pids" ] || kill $pids 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
OLD=$(date -d '5 days ago' +%Y%m%d%H%M)
TWO=$(date -d '2 days ago' +%Y%m%d%H%M)
setup() {
  rm -rf "$T/tmp" "$T/outside" "$T/repo"; mkdir -p "$T/tmp" "$T/outside"
  echo keep > "$T/outside/precious"
  mkdir -p "$T/tmp/olddir/sub"; head -c 2048 /dev/zero > "$T/tmp/olddir/sub/f"
  echo x > "$T/tmp/oldfile"; echo x > "$T/tmp/newfile"
  mkdir "$T/tmp/oldtop-newinside"; echo x > "$T/tmp/oldtop-newinside/fresh"
  mkdir "$T/tmp/busy"
  ln -s "$T/outside" "$T/tmp/link"
  git init -q "$T/repo" || exit 1
  git -C "$T/repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m i \
    || { echo "SETUP FAIL: commit"; exit 1; }
  git -C "$T/repo" worktree add -q "$T/tmp/wtlive" 2>/dev/null
  echo u > "$T/tmp/wtlive/untracked"      # dirty: never removed
  # #2448: worktrees inside the clone
  for w in a b c d; do
    git -C "$T/repo" worktree add -q -b "br$w" "$T/repo/.wt$w" \
      || { echo "SETUP FAIL: .wt$w"; exit 1; }
  done
  echo u > "$T/repo/.wtb/untracked"
  find "$T/repo/.wta" "$T/repo/.wtb" "$T/repo/.wtd" -exec touch -h -t "$OLD" {} +
  # #2648: pushed (e,f,g,h: e pushed, f ahead, g no upstream) and unreadable
  git init -q --bare "$T/remote.git"
  git -C "$T/repo" remote add origin "$T/remote.git"
  for w in e f g h; do
    git -C "$T/repo" worktree add -q -b "br$w" "$T/repo/.wt$w" \
      || { echo "SETUP FAIL: .wt$w"; exit 1; }
  done
  for w in e f h; do git -C "$T/repo/.wt$w" push -q -u origin "br$w" 2>/dev/null; done
  git -C "$T/repo/.wtf" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m ahead
  echo u > "$T/repo/.wth/untracked"       # pushed but dirty
  mkdir -p "$T/tmp/unread/sub" "$T/tmp/unread/sub2"; echo x > "$T/tmp/unread/sub/f"
  chmod 000 "$T/tmp/unread/sub" "$T/tmp/unread/sub2"
  find "$T/repo/.wte" "$T/repo/.wtf" "$T/repo/.wtg" "$T/repo/.wth" -exec touch -h -t "$TWO" {} +
  mkdir "$T/tmp/wtdead"
  git -C "$T/repo" worktree add -q "$T/tmp/wtgone" 2>/dev/null
  rm -rf "$T/tmp/wtgone"                  # stale record: prune drops it
  find "$T/tmp" -mindepth 1 ! -name fresh ! -name newfile -exec touch -h -t "$OLD" {} + 2>/dev/null
  touch -h -t "$OLD" "$T/tmp/oldtop-newinside"
}
export CLEAN_TMP_DIRS="$T/tmp" CLEAN_TMP_REPOS="$T/repo"
setup
(cd "$T/tmp/busy" && exec sleep 300) & pids="$pids $!"
(cd "$T/repo/.wtd" && exec sleep 300) & pids="$pids $!"
sleep 0.2; touch -t "$OLD" "$T/tmp/busy"
out=$(sh "$S" --dry-run 2>&1)
chk "dry run lists old dir" '[[ $out == *"would delete"*"/olddir"* ]]'
chk "dry run lists old file" '[[ $out == *"/oldfile"* ]]'
chk "dry run prints total" '[[ $out == *"would delete 5 entries"* ]]'
chk "dry run deletes nothing" '[ -d "$T/tmp/olddir" ] && [ -f "$T/tmp/oldfile" ]'
chk "dry run lists old clean worktree" '[[ $out == *"would remove worktree"*"/.wta"* ]]'
chk "dry run worktree total" '[[ $out == *"would remove 2 worktrees, 0 MB; kept 7"* ]]'
chk "dry run removes no worktree" '[ -d "$T/repo/.wta" ]'
chk "(b) dirty worktree not listed" '[[ $out != *"/.wtb"* ]]'
out=$(sh "$S" 2>&1)
chk "old dir deleted" '[ ! -e "$T/tmp/olddir" ]'
chk "old file deleted" '[ ! -e "$T/tmp/oldfile" ]'
chk "new file kept" '[ -f "$T/tmp/newfile" ]'
chk "dir with fresh content kept" '[ -f "$T/tmp/oldtop-newinside/fresh" ]'
chk "live cwd kept" '[ -d "$T/tmp/busy" ]'
chk "registered worktree kept" '[ -d "$T/tmp/wtlive" ]'
chk "unregistered old dir deleted" '[ ! -e "$T/tmp/wtdead" ]'
chk "symlink removed as link" '[ ! -L "$T/tmp/link" ]'
chk "symlink target untouched" '[ -f "$T/outside/precious" ]'
chk "stale worktree pruned" '! git -C "$T/repo" worktree list | grep -q wtgone'
chk "(a) old clean worktree removed" '[ ! -e "$T/repo/.wta" ]'
chk "(a) its branch stays" 'git -C "$T/repo" rev-parse -q --verify bra >/dev/null'
chk "(b) worktree with untracked file kept" '[ -f "$T/repo/.wtb/untracked" ]'
chk "(c) fresh worktree kept" '[ -d "$T/repo/.wtc" ]'
chk "(d) worktree held by a cwd kept" '[ -d "$T/repo/.wtd" ]'
chk "main worktree kept" '[ -d "$T/repo/.git" ]'
chk "(e) pushed worktree removed after 2 days" '[ ! -e "$T/repo/.wte" ]'
chk "(e) its branch stays" 'git -C "$T/repo" rev-parse -q --verify bre >/dev/null'
chk "(f) unpushed commit kept" '[ -d "$T/repo/.wtf" ]'
chk "(g) no upstream kept" '[ -d "$T/repo/.wtg" ]'
chk "(h) pushed but dirty kept" '[ -f "$T/repo/.wth/untracked" ]'
chk "dir with unreadable parts deleted" '[ ! -e "$T/tmp/unread" ]'
out=$(sh "$S" --days x 2>&1); rc=$?
chk "bad --days exits 2" '[ $rc = 2 ]'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
