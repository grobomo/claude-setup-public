#!/bin/bash
# Every retire/fold row in timers.tsv (host empty or main) needs
# its file in retired-units.d, or the clock keeps running the
# old unit (#2705, part of #1728). TSV= and D= override paths.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
TSV=${TSV:-$here/wiki/inventory/timers.tsv}
D=${D:-$here/modules/claude/continuous-work/retired-units.d}
# Names whose file is still to come (cards #2701, #2702). They
# wait on Phase 6 (#2148): their files come after the installer's
# enable loop drops them (see enabled_check below).
PENDING="claude-wake claude-work"
[ -f "$TSV" ] || { echo "FAIL: no $TSV"; exit 1; }
[ -d "$D" ] || { echo "FAIL: no $D"; exit 1; }
# check TSV DIR: prints one FAIL per missing name, returns 1 if any.
check() {
fail=0
names=$(awk -F'\t' '/^#/ {next}
  ($2=="retire"||$2=="fold") && ($4==""||$4=="main") {
  n=$1; sub(/\.timer$/,"",n); print n }' "$1")
for n in $names; do
  pend=0
  for p in $PENDING; do [ "$p" = "$n" ] && pend=1; done
  if [ -e "$2/$n" ]; then
    [ $pend = 1 ] && echo "ok: $n now covered, drop it from PENDING"
  elif [ $pend = 0 ]; then
    echo "FAIL: $n is retire/fold in timers.tsv but $2/$n is missing"
    fail=1
  fi
done
return $fail
}
INST=${INST:-$here/modules/claude/continuous-work/install-continuous-work.sh}
# enabled_check INSTALLER DIR: a unit the installer still enables
# must have no file in DIR, or the next deploy stops it before the
# Phase 6 gsu run (#2706). Names come from every `for n in ...; do`.
enabled_check() {
efail=0
for n in $(sed -n 's/^[[:space:]]*for n in \(.*\); do.*/\1/p' "$1"); do
  if [ -e "$2/$n" ]; then
    echo "FAIL: $n has a retired-units.d file but install-continuous-work.sh still enables it (Phase 6, #2148, retires it first)"
    efail=1
  fi
done
return $efail
}
# Self-check: a fake retire row with no file must fail, so a
# broken check cannot pass silently on real data.
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
printf 'fake-x.timer\tretire\tx\n' > "$w/t"
if check "$w/t" "$w" | grep -q 'FAIL: fake-x '; then :; else
  echo "FAIL: self-check: a missing file was not detected"; exit 1
fi
# Self-check: a fake installer enabling one name plus a file for it
# must fail.
mkdir "$w/d"; : > "$w/d/fake-y"
printf '  for n in fake-y; do\n' > "$w/i"
if enabled_check "$w/i" "$w/d" | grep -q 'FAIL: fake-y '; then :; else
  echo "FAIL: self-check: an enabled unit with a file was not detected"; exit 1
fi
check "$TSV" "$D" || exit 1
[ -f "$INST" ] || { echo "FAIL: no $INST"; exit 1; }
enabled_check "$INST" "$D" || exit 1
echo "PASS: retired-units.d covers timers.tsv"
