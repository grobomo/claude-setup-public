#!/usr/bin/env bash
# Checks modules/claude/continuous-work/retired-units.d (#2568):
# each file holds one line "OLD NEW CARD" and OLD is the file name.
# D may point at a copy (the test uses a bad one to prove it fails).
cd "$(dirname "$0")/.." || exit 1
D=${D:-modules/claude/continuous-work/retired-units.d}
check() {
  local f n l bad=0
  [ -n "$(ls "$1" 2>/dev/null)" ] || { echo "FAIL: $1 empty"; return 1; }
  for f in "$1"/*; do
    n=$(basename "$f"); l=$(wc -l <"$f")
    read -r -a w <"$f"; set -- "${w[@]}"
    if [ "$l" != 1 ] || [ $# != 3 ] || [ "$1" != "$n" ]; then
      echo "FAIL: $n: need one line 'OLD NEW CARD' with OLD=$n"; bad=1
    fi
  done
  return $bad
}
check "$D" && echo "ok: every file is one line named OLD" || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp "$D"/* "$T"/; echo "other cleanups.timer 1" >"$T/first-name"
if check "$T" >/dev/null; then echo "FAIL: bad file passed"; exit 1
else echo "ok: file naming another unit fails"; fi
