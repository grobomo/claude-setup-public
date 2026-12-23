#!/bin/bash
# #2434, #2436: nine module READMEs have a "## First steps" heading with
# at least one non-blank line below it, before the next heading.
# ROOT overrides the repo root (mutation tests).
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0
for m in deadman hooks hub ingest monitoring pain review-agent runner system; do
  r="$D/modules/$m/README.md"
  n=$(awk '/^## First steps$/{f=1;next} /^#{1,6} /{f=0}
    f&&NF{c++} END{print c+0}' "$r" 2>/dev/null)
  if [ "${n:-0}" -lt 1 ]; then
    echo "FAIL: modules/$m/README.md: no First steps text"; fail=1
  fi
done
# A step that runs an installer must pass the argument its header names
# (usage line "script.sh WORD" with WORD in capitals, e.g. USER).
for m in deadman hooks hub ingest monitoring pain review-agent runner system; do
  r="$D/modules/$m/README.md"
  for s in $(grep -o 'modules/[a-z-]*/[A-Za-z0-9_-]*\.sh' "$r" 2>/dev/null | sort -u); do
    f="$D/$s"; [ -f "$f" ] || continue
    a=$(sed -n '1,3p' "$f" | grep -o "$(basename "$s") [A-Z][A-Z_]*" | head -1 | cut -d' ' -f2)
    [ -n "$a" ] || continue
    grep -q "$s $a\b" <(awk '/^## First steps$/{f=1;next} /^#{1,6} /{f=0} f' "$r") ||
      { echo "FAIL: modules/$m/README.md: First steps run $s without $a"; fail=1; }
  done
done
[ $fail = 0 ] && echo "ok: nine READMEs have First steps"
exit $fail
