#!/bin/bash
# Lint (#2119): every gsu-file pin in wiki/queue/*.steps matches the
# file it names, in the tree under ROOT (default: this checkout, i.e.
# HEAD in CI). A PR that edits a pinned file fails here until it
# updates the pin; tools/approval-queue refuses a drifted pin later,
# when the user taps approve. Runs on every PR (local-tests, empty prefix).
set -u
ROOT=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
fails=0 n=0
for s in "$ROOT"/wiki/queue/*.steps; do
  [ -f "$s" ] || continue
  while read -r kw src _dest want _; do
    [ "$kw" = gsu-file ] || continue
    n=$((n+1))
    if [ ! -f "$ROOT/$src" ]; then
      echo "FAIL: ${s#"$ROOT"/}: SRC $src is missing"; fails=$((fails+1)); continue
    fi
    got=$(sha256sum "$ROOT/$src" | cut -d' ' -f1)
    if [ "$got" != "$want" ]; then
      echo "FAIL: ${s#"$ROOT"/}: SRC $src"
      echo "  pin: $want"
      echo "  now: $got"
      fails=$((fails+1))
    fi
  done < "$s"
done
if [ "$fails" = 0 ]; then echo "PASS: $n pins current"; exit 0; fi
echo "FAIL: $fails of $n pins drifted; update the pin in the steps file"; exit 1
