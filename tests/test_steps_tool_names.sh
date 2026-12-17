#!/bin/bash
# #668: tool names in wiki/queue/*.steps comment lines must
# exist, so a stale name (e.g. a made-up "claude-reboot")
# fails. Checked: tools/NAME paths (tracked file) and
# claude-NAME words (a tracked file or dir whose name minus
# extension matches, or an install target in a gsu-file
# line). claude-* inside a path (/var/log/claude-x) is skipped.
# Env: D=repo root (default: this repo), for the tests.
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
cd "$D" || exit 2
files=$(ls wiki/queue/*.steps 2>/dev/null)
# An empty queue is valid (all steps retired).
[ -n "$files" ] || { echo "ok no .steps files (nothing to check)"; exit 0; }
known=$( { git ls-files | awk -F/ '{for(i=1;i<=NF;i++){n=$i; sub(/\.[a-z]+$/,"",n); print n}}'
  # shellcheck disable=SC2086
  grep -h '^gsu-file ' $files | awk '{n=split($3,a,"/"); print a[n]}'; } | sort -u)
bad=0; n=0
# shellcheck disable=SC2086
while IFS=: read -r f ln text; do
  for w in $(echo "$text" | grep -oP '(?<![/\w-])(claude-[a-z0-9-]+|tools/[\w.-]+)'); do
    n=$((n+1))
    case $w in
      tools/*) [ -e "$w" ] || { echo "FAIL $f:$ln: no such file $w"; bad=1; } ;;
      *) echo "$known" | grep -qxF "$w" || { echo "FAIL $f:$ln: unknown tool $w"; bad=1; } ;;
    esac
  done
done < <(grep -Hn '^#' $files)
[ $bad -eq 0 ] && echo "ok: $n tool names checked"
exit $bad
