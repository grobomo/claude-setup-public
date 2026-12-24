#!/bin/sh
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
# Then each registered worktree of my repos other than the main one
# (#2448: .wtN dirs inside clones fill the disk) is removed with
# `git worktree remove` (never --force; the branch stays) when ALL
# hold: nothing in it is newer than N days, no process of mine has
# its cwd in it, and `git status --porcelain` is empty.
# A worktree whose branch has an upstream and no commits ahead of it
# (all pushed, #2648) goes after 1 day instead of N: a busy worker
# leaves about 50 a day. No upstream or detached HEAD: the N-day rule.
# Before the rm of a /tmp entry, chmod -R u+rwx it, so a dir with an
# unreadable part (mode 000) is deleted too (#2648).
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
case $days in ''|*[!0-9]*) echo "clean-own-tmp: bad --days" >&2; exit 2 ;; esac
me=$(id -un)
PROC=${CLEAN_TMP_PROC:-/proc}
# POSIX sh (CI checks this folder with -s sh): lists are newline-
# separated strings. Names holding a newline are never deleted
# (find skips them below), so splitting on newlines is safe.
nl='
'
if [ -n "${CLEAN_TMP_REPOS+x}" ]; then
  repos=$CLEAN_TMP_REPOS
else
  repos=
  for g in "$HOME"/*/.git; do [ -e "$g" ] && repos="$repos ${g%/.git}"; done
fi
dirs=${CLEAN_TMP_DIRS:-/tmp /var/tmp}

# Paths to keep: registered worktrees and live cwds of my processes.
keep=
for r in $repos; do
  [ "$dry" = 1 ] || git -C "$r" worktree prune 2>/dev/null
  wl=$(git -C "$r" worktree list --porcelain 2>/dev/null)
  while IFS= read -r l; do
    case $l in "worktree "*) keep="$keep${l#worktree }$nl" ;; esac
  done <<EOT
$wl
EOT
done
cwds=
for c in "$PROC"/[0-9]*/cwd; do
  p=$(readlink "$c" 2>/dev/null) && cwds="$cwds${p% (deleted)}$nl"
done
keep="$keep$cwds"
cwd_in() { # cwd_in DIR: true if a live cwd of mine is DIR or inside it
  while IFS= read -r k; do
    [ -n "$k" ] || continue
    case $k in "$1"|"$1"/*) return 0 ;; esac
  done <<EOT
$cwds
EOT
  return 1
}
held() { # held ENTRY: true if a kept path is ENTRY or inside it
  while IFS= read -r k; do
    [ -n "$k" ] || continue
    case $k in "$1"|"$1"/*) return 0 ;; esac
  done <<EOT
$keep
EOT
  return 1
}

total=0 n=0 skipped=0
for d in $dirs; do
  [ -d "$d" ] || continue
  list=$(find -P "${d%/}" -mindepth 1 -maxdepth 1 -user "$me" \
    -mtime +"$days" ! -name "*$nl*" -print 2>/dev/null)
  while IFS= read -r e; do
    [ -n "$e" ] || continue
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
      [ -L "$e" ] || chmod -R u+rwx -- "$e" 2>/dev/null
      rm -rf -- "$e" 2>/dev/null || echo "clean-own-tmp: could not fully delete $e"
      echo "deleted ${kb}K $e"
    fi
    total=$((total+kb)) n=$((n+1))
  done <<EOT
$list
EOT
done
verb=deleted; [ "$dry" = 1 ] && verb="would delete"
echo "clean-own-tmp: $verb $n entries, $((total/1024)) MB; kept $skipped (in use)"

# Finished worktrees (#2448). The first line of the list is the main
# worktree: never touched.
wtotal=0 wn=0 wkept=0
for r in $repos; do
  wl=$(git -C "$r" worktree list --porcelain 2>/dev/null) || continue
  first=1
  while IFS= read -r l; do
    case $l in "worktree "*) ;; *) continue ;; esac
    w=${l#worktree }
    if [ "$first" = 1 ]; then first=0; continue; fi
    [ -d "$w" ] || continue
    wd=$days
    if [ "$days" -gt 1 ] && [ "$(git -C "$w" rev-list --count '@{u}..HEAD' 2>/dev/null)" = 0 ]; then
      wd=1   # pushed: nothing ahead of its upstream
    fi
    if cwd_in "$w" ||
       [ -n "$(find -P "$w" -mtime -"$((wd+1))" -print -quit 2>/dev/null)" ] ||
       ! st=$(git -C "$w" status --porcelain 2>/dev/null) || [ -n "$st" ]; then
      wkept=$((wkept+1)); continue
    fi
    kb=$(du -sk -P "$w" 2>/dev/null | cut -f1); kb=${kb:-0}
    if [ "$dry" = 1 ]; then
      echo "would remove worktree ${kb}K $w"
    elif git -C "$r" worktree remove "$w" 2>/dev/null; then
      echo "removed worktree ${kb}K $w"
    else
      echo "clean-own-tmp: git worktree remove refused $w"; continue
    fi
    wtotal=$((wtotal+kb)) wn=$((wn+1))
  done <<EOT
$wl
EOT
done
verb=removed; [ "$dry" = 1 ] && verb="would remove"
echo "clean-own-tmp: $verb $wn worktrees, $((wtotal/1024)) MB; kept $wkept"
exit 0
