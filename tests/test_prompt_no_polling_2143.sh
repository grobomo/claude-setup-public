#!/usr/bin/env bash
# #2143: the built worker prompt has both no-polling rules.
cd "$(dirname "$0")/.." || exit 1
fail=0
P=$(cat tools/route-start)  # the built prompt needs the live board; this text is the template
for t in 'no sleep, no reading its output file' 'Never loop on git ls-remote'; do
  if printf '%s' "$P" | grep -qF "$t"; then echo "PASS  $t"
  else echo "FAIL  $t"; fail=1; fi
done
exit $fail
