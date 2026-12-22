#!/bin/bash
# Test (#1979): the retire how-to holds every manager step of the
# Phase 6 plan, each with its command, a Check and an Undo.
# Plan step N (section "Needs the manager") = how-to "## Step N".
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PLAN=${PLAN:-$D/wiki/plans/rebuild-phase-6.md}
HOWTO=${HOWTO:-$D/wiki/howto/retire-old-system.md}
fail=0
bad() { echo "FAIL: $*"; fail=1; }

# numbered lines of the plan section
steps=$(awk '/^## Needs the manager/{s=1;next} /^## /{s=0}
  s && /^[0-9]+\. /' "$PLAN")
n=$(printf '%s\n' "$steps" | grep -c .)
[ "$n" -eq 7 ] || bad "plan lists $n manager steps, expected 7"

while IFS= read -r line; do
  [ -n "$line" ] || continue
  num=${line%%.*}
  sec=$(awk -v n="$num" '$0 ~ "^## Step " n ":"{s=1;next}
    /^## /{s=0} s' "$HOWTO")
  [ -n "$sec" ] || { bad "step $num: no section in how-to"; continue; }
  # commands named in the plan line must appear in the section
  for c in $(printf '%s\n' "$line" | grep -oE \
      'tools/[a-z-]+|claude-[a-z-]+\.timer|keep-working-on-stop|deploy-main' \
      | sort -u); do
    printf '%s\n' "$sec" | grep -qF -- "$c" \
      || bad "step $num: command '$c' missing"
  done
  printf '%s\n' "$sec" | grep -qE '(^|[^A-Za-z])Check' \
    || bad "step $num: no Check line"
  printf '%s\n' "$sec" | grep -qE '(^|[^A-Za-z])Undo' \
    || bad "step $num: no Undo line"
done <<< "$steps"

# shellcheck the scripted block (the one with a shebang)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
awk -v d="$T" '/^```/{if(o){o=0;close(f)}else{o=1;k++;f=d"/b"k}
  next} o{print > f}' "$HOWTO"
cnt=0
for f in "$T"/b*; do
  head -1 "$f" | grep -q '^#!/bin/bash' || continue
  cnt=$((cnt+1))
  shellcheck "$f" || bad "shellcheck failed on scripted block"
done
[ "$cnt" -ge 1 ] || bad "no scripted block found"

[ "$fail" -eq 0 ] && echo "PASS"
exit "$fail"
