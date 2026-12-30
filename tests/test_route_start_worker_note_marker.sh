#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Hermetic: reads tools/route-start only.
# Every prompt that asks for a PR comment must
# say to end it with the worker-note marker (#4205).
cd "$(dirname "$0")/.." || exit 1
fail=0
for c in FIX_RULES CHANGE_RULES WAKE_RULES; do
  body=$(awk -v c="$c" '$0 ~ "^"c" = \"\"\""{f=1}
    f{print} f&&/^"""$/{exit}' tools/route-start)
  if [ -z "$body" ]; then echo "FAIL  $c not found"; fail=1; continue; fi
  if ! grep -qi 'PR comment\|comment on the PR' <<<"$body"; then
    echo "SKIP  $c has no PR comment"; continue; fi
  if grep -qF '<!-- worker-note -->' <<<"$body"
  then echo "PASS  $c has marker"
  else echo "FAIL  $c lacks marker"; fail=1; fi
done
exit $fail
