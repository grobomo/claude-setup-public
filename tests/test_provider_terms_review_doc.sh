#!/usr/bin/env bash
# #3617: wiki/howto/provider-terms-review.md keeps its parts: Index
# line; 'Draft. Not legal advice.' near the top; seven numbered
# points (the last is Record), each with one 'Look for:' and one
# 'If no:' line; the scripted sign-in 'If no:' names Track 1 and
# the plan; a Sources part with >= 2 links; code lines <= 38
# columns; no IP and no provider name. PAGE overrides the page
# (mutations).
# Usage: bash tests/test_provider_terms_review_doc.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/provider-terms-review.md}
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
chk() { local n=$1; shift; if "$@"; then ok "$n"; else bad "$n"; fi; }

chk "index line" grep -q '^<!-- Index: ' "$PAGE"
chk "draft line near top" bash -c 'head -8 "$1" | grep -q "^Draft. Not legal advice.$"' _ "$PAGE"
for n in 1 2 3 4 5 6 7; do
  chk "point $n" grep -q "^$n\. " "$PAGE"
done
chk "7 Look for lines" test "$(grep -c '^   - Look for:' "$PAGE")" = 7
chk "7 If no lines" test "$(grep -c '^   - If no:' "$PAGE")" = 7
sign=$(grep -A2 '^1\. ' "$PAGE")
chk "sign-in If no names Track 1 + plan" \
  bash -c 'grep -q "Track 1" <<<"$1" && grep -q "plans/new-customer-deploy.md" <<<"$1"' _ "$sign"
chk "Record point names private wiki" \
  bash -c 'grep -A3 "^7\. " "$1" | grep -q "private wiki"' _ "$PAGE"
chk "Sources part" grep -q '^## Sources' "$PAGE"
src=$(awk '/^## Sources/{s=1;next} s' "$PAGE")
chk "Sources has >= 2 links" test "$(grep -c '](' <<<"$src")" -ge 2
long=$(awk '/^```/{b=!b;next} b&&length($0)>38' "$PAGE")
chk "code lines <= 38 columns" test -z "$long"
chk "no IP address" bash -c '! grep -Eq "[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+" "$1"' _ "$PAGE"
chk "no provider named" bash -c '! grep -Eiq "hetzner|digitalocean|linode|vultr|ovh|aws|azure|amazon|google" "$1"' _ "$PAGE"
[ "$fails" -eq 0 ] && echo "all ok" && exit 0
exit 1
