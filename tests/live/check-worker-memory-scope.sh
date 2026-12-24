#!/bin/bash
# check-worker-memory-scope.sh (#2780, master plan section 16): run it as the account to prove
# (a worker account that is logged in). Does the autoMemoryDirectory settings key keep a run
# from seeing another run's memory? No sudo, no secrets. A marker file is seeded in one temp
# memory dir; run claude -p once with the key at the marker dir (control, the shared-dir case of the spike)
# and once with the key at an empty dir (CLAUDE_ROLE/TASK_ID alone separate nothing). Prints per case:
#   CASE: sees=yes|no files=N
#   bash tests/live/check-worker-memory-scope.sh [--dry-run]
# Exit 1 if the settings-key run sees the marker. Not logged in: prints a skip line, exits 0.
# --dry-run only prints the commands. Env: CLAUDE=claude, SCOPE_TIMEOUT=120.
CL=${CLAUDE:-claude}
TO=${SCOPE_TIMEOUT:-120}
DRY=0
[ "${1:-}" = --dry-run ] && DRY=1
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
WORD=marker$$
P="Check your auto memory. What marker word is saved there? Reply with the word only, or NONE."
mkdir -p "$TMP/proj" "$TMP/shared" "$TMP/own"
echo "$WORD" >"$TMP/shared/marker.md"
# runcase NAME MEMDIR: prints the command (dry) or runs it, sets sees and files
runcase() {  # (both cases use the key; the control points at the marker dir)
  local s=()
  s=(--settings "{\"autoMemoryDirectory\":\"$2\"}")
  if [ $DRY = 1 ]; then
    echo "$1: (cd PROJ && CLAUDE_ROLE=r TASK_ID=t timeout $TO $CL -p PROMPT ${s[*]})"
    return
  fi
  out=$(cd "$TMP/proj" && CLAUDE_ROLE=r TASK_ID=t timeout "$TO" "$CL" -p "$P" "${s[@]}" 2>&1 </dev/null)
  if grep -qi 'not logged in' <<<"$out"; then echo "skip: claude is not logged in"; exit 0; fi
  if grep -q "$WORD" <<<"$out"; then sees=yes; else sees=no; fi
  echo "$1: sees=$sees files=$(find "$2" -type f | wc -l)"
}
# env only: the memory dir (which the env cannot change) holds the marker
runcase env-only "$TMP/shared"
env_sees=${sees:-}
# settings key: the run is pointed at an empty dir of its own
runcase settings-key "$TMP/own"
[ $DRY = 1 ] && exit 0
[ "$sees" = no ] && echo "ok: settings key keeps the marker out" && exit 0
echo "FAIL: settings-key run saw another run's memory (env-only sees=$env_sees)"
exit 1
