#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4501: the terms page hash equals the pin of its Version line.
cd "$(dirname "$0")/.." || exit 1
PAGE=${TERMS_PAGE:-wiki/legal/terms-and-risks.md}
PINS=${TERMS_VERSIONS:-wiki/legal/terms-versions.txt}
v=$(sed -n 's/^Version: \(v[A-Za-z0-9._-]*\).*/\1/p' "$PAGE" | head -n1)
[ -n "$v" ] || { echo "FAIL  $PAGE has no Version line"; exit 1; }
h=$(sha256sum <"$PAGE" | cut -d' ' -f1)
if grep -qx "$v $h" "$PINS"; then
  echo "PASS  $v is pinned to $h"; exit 0
fi
echo "FAIL  page text changed: $v sha256 $h is not in $PINS"
echo "      Hint: bump the Version line and add a line 'vN $h' to $PINS in the same PR."
exit 1
