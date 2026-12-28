#!/bin/bash
# #1199: every customer-facing how-to is linked from wiki/legal/README.md.
cd "$(dirname "$0")/.." || exit 1
R=${README:-wiki/legal/README.md}
pass=0 fail=0
for f in wiki/howto/customer-*.md wiki/howto/assisted-console-run.md wiki/howto/console-provider-profile.md; do
  b=$(basename "$f")
  if grep -q "(\.\./howto/$b)" "$R"; then echo "PASS  linked: $b"; pass=$((pass+1))
  else echo "FAIL  not linked: $b"; fail=$((fail+1)); fi
done
echo "pass=$pass fail=$fail"; [ $fail = 0 ] && [ $pass -ge 6 ]
