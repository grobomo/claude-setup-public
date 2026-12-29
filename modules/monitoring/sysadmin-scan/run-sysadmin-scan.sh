#!/bin/bash
# run-sysadmin-scan.sh: run every check-*.sh next to this file (non-root host
# checks, #3972, part of #1728); scan and report only, no fixes.
# One card per "HOST: CHECK" key; a key already carded is not carded again
# until it clears and comes back. One check breaking never stops the others.
# Exit: 0 clean, 1 findings (cards opened), 2 a check or the board failed.
# Env (test hooks): SCAN_DIR, SCAN_STATE (state dir), SCAN_BOARD (board tool)
here=$(cd "$(dirname "$0")" && pwd -P)
repo=$(cd "$here/../../.." && pwd -P)
dir=${SCAN_DIR:-$here}
state=${SCAN_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/claude-setup/sysadmin-scan}
board=${SCAN_BOARD:-$repo/tools/board}
mkdir -p "$state" || exit 2
seen=$state/carded; touch "$seen"
all=$(mktemp); keep=$(mktemp); trap 'rm -f "$all" "$keep"' EXIT
rc=0
failed=
for c in "$dir"/check-*.sh; do
  [ -f "$c" ] || continue
  if ! bash "$c" >>"$all"; then
    echo "sysadmin-scan: $(basename "$c") failed" >&2; rc=2
    failed="$failed $(basename "$c" .sh | sed 's/^check-//')"
  fi
done
found=0
while IFS= read -r key; do
  [ -n "$key" ] || continue
  found=1
  if grep -qxF "$key" "$seen"; then echo "$key" >>"$keep"; continue; fi
  body=$(grep -F "$key: " "$all")
  if "$board" add Queued "Sysadmin scan: $key" "$body" >/dev/null; then
    echo "$key" >>"$keep"; echo "sysadmin-scan: card opened: $key"
  else
    echo "sysadmin-scan: board add failed: $key" >&2; rc=2
  fi
done < <(awk -F': ' 'NF>=3{print $1": "$2}' "$all" | sort -u)
# a failed check's output is incomplete: keep its old keys so they stay carded
for n in $failed; do grep -E ": $n\$" "$seen" >>"$keep"; done
cp "$keep" "$seen"
[ $rc -ne 0 ] || rc=$found
exit $rc
