#!/bin/bash
# Fails if a code-block line in the listed wiki pages is over 38 columns (rule 9).
cd "$(dirname "$0")/.." || exit 1
FILES=${WIDTH_FILES:-"wiki/howto/ssh-disconnects-and-tmux.md wiki/howto/watch-verify.md wiki/plans/totp-approval.md"}
bad=$(for f in $FILES; do
  awk -v f="$f" '/^```/{c=!c;next} c&&length>38{print f":"NR": "$0}' "$f"
done)
if [ -n "$bad" ]; then echo "FAIL: code lines over 38:"; echo "$bad"; exit 1; fi
echo "PASS: code lines fit 38 columns"
