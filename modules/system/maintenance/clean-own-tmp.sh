#!/bin/bash
# clean-own-tmp.sh: delete MY old entries in /tmp and /var/tmp (#1142).
# Run as each worker (no root, no sudo). Why: workers leave temp
# worktrees and mktemp dirs much faster than the 10-day tmpfiles rule
# removes them (#749: 11 GB in /tmp, disk at 93%).
#
# usage: clean-own-tmp.sh [--dry-run] [--days N]
# A top-level entry of each dir is deleted only when ALL hold:
# - owned by me (find -P: symlinks are never followed);
# - it and everything inside are older than N days (default 2);
# - no process of mine has its cwd in it;
# - it is not (and holds no) git worktree still registered in one of
#   my repos (git worktree prune runs first, so dead ones go).
# A symlink entry is removed as a link; its target is never touched.
# --dry-run prints what it would delete and the total, deletes nothing.
# Exit 0 (also when an rm fails: next run tries again), 2 usage.
# Env: CLEAN_TMP_DIRS ("/tmp /var/tmp"), CLEAN_TMP_REPOS (git repos,
# default: every $HOME/*/.git), CLEAN_TMP_PROC (/proc).
set -u
dry=0 days=2
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry=1 ;;
    --days) days=${2:-}; shift ;;
    *) echo "usage: clean-own-tmp.sh [--dry-run] [--days N]" >&2; exit 2 ;;
  esac
  shift
done
[[ $days =~ ^[0-9]+$ ]] || { echo "clean-own-tmp: bad --days" >&2; exit 2; }
me=$(id -un)
PROC=${CLEAN_TMP_PROC:-/proc}
if [ -n "${CLEAN_TMP_REPOS+x}" ]; then
  read -r -a repos <<<"$CLEAN_TMP_REPOS"
else
  repos=()
  for g in "$HOME"/*/.git; do [ -e "$g" ] && repos+=("${g%/.git}"); done
fi
read -r -a dirs <<<"${CLEAN_TMP_DIRS:-/tmp /var/tmp}"

# Paths to keep: registered worktrees and live cwds of my processes.
keep=()
for r in "${repos[@]}"; do
  [ "$dry" = 1 ] || git -C "$r" worktree prune 2>/dev/null
  while IFS= read -r l; do
    [[ $l == "worktree "* ]] && keep+=("${l#worktree }")
  done < <(git -C "$r" worktree list --porcelain 2>/dev/null)
done
for c in "$PROC"/[0-9]*/cwd; do
  p=$(readlink "$c" 2>/dev/null) && keep+=("${p% (deleted)}")
done
held() { # held ENTRY: true if a kept path is ENTRY or inside it
  local k
  for k in "${keep[@]}"; do
    [ "$k" = "$1" ] || [[ $k == "$1"/* ]] && return 0
  done
  return 1
}

total=0 n=0 skipped=0
for d in "${dirs[@]}"; do
  [ -d "$d" ] || continue
  while IFS= read -r -d '' e; do
    if held "$e"; then skipped=$((skipped+1)); continue; fi
    # anything inside newer than N days: still in use, keep
    if [ -d "$e" ] && [ ! -L "$e" ] &&
       [ -n "$(find -P "$e" -mtime -"$((days+1))" -print -quit 2>/dev/null)" ]; then
      skipped=$((skipped+1)); continue
    fi
    kb=$(du -sk -P "$e" 2>/dev/null | cut -f1)
    kb=${kb:-0}
    if [ "$dry" = 1 ]; then
      echo "would delete ${kb}K $e"
    else
      rm -rf -- "$e" 2>/dev/null || echo "clean-own-tmp: could not fully delete $e"
      echo "deleted ${kb}K $e"
    fi
    total=$((total+kb)) n=$((n+1))
  done < <(find -P "${d%/}" -mindepth 1 -maxdepth 1 -user "$me" -mtime +"$days" -print0 2>/dev/null)
done
verb=deleted; [ "$dry" = 1 ] && verb="would delete"
echo "clean-own-tmp: $verb $n entries, $((total/1024)) MB; kept $skipped (in use)"
exit 0
