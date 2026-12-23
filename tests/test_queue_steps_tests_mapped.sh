#!/bin/bash
# Lint (#2488): for each wiki/queue/N.steps that has a
# tests/test_queue_N_steps.sh, every gsu-file source path must select
# that test in tools/run-local-tests --list. Else a PR that edits a
# pinned file skips the test that would show the pin is stale.
# Runs on every PR (local-tests, empty prefix).
set -u
ROOT=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
cd "$ROOT" || exit 1
fails=0 n=0
for s in wiki/queue/*.steps; do
  [ -f "$s" ] || continue
  num=$(basename "$s" .steps)
  t=tests/test_queue_${num}_steps.sh
  [ -f "$t" ] || continue
  while read -r kw src _; do
    [ "$kw" = gsu-file ] || continue
    n=$((n+1))
    if ! tools/run-local-tests --list "$src" 2>/dev/null | grep -qxF "bash $t"; then
      echo "FAIL: $s: $src does not select $t"
      echo "  add to tools/local-tests.d/queue-$num-steps.conf:"
      printf '  %s\tbash %s\n' "$src" "$t"
      fails=$((fails+1))
    fi
  done < "$s"
done
if [ "$fails" = 0 ]; then echo "PASS: $n pinned paths select their steps test"; exit 0; fi
echo "FAIL: $fails of $n pinned paths miss their steps test"; exit 1
