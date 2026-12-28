#!/bin/bash
# #1204: the consent page (plan new-customer-deploy, phase 2.1)
# must keep the draft header and name every lock and record item
# of phases 2.2/2.3. Fail if one goes missing.
cd "$(dirname "$0")/../../.." || exit 1
F=${CONSENT_FILE:-wiki/legal/assisted-setup-consent.md}
pass=0 fail=0
has() {  # has LABEL REGEX
  if grep -qiE -- "$2" "$F"; then
    echo "PASS  $1"; pass=$((pass+1))
  else
    echo "FAIL  $1 (no /$2/)"; fail=$((fail+1))
  fi
}
has "draft header" 'Draft\. Not legal advice\. Needs review by a lawyer'
has "version line" '^Terms: .no-billing. v[0-9]+\.[0-9]+'
has "root access said" 'console access means root access'
has "acceptance text" 'I accept terms no-billing v[0-9.]+ sha256:'
# the four "never" items, inside the "never do" section only
NEVER=$(awk '/^## What Claude will never do/{on=1;next}
  /^## /{on=0} on' "$F")
for w in billing 'other server' 'password' 'support ticket'; do
  if grep -qi -- "$w" <<<"$NEVER"; then
    echo "PASS  never: $w"; pass=$((pass+1))
  else
    echo "FAIL  never: $w"; fail=$((fail+1))
  fi
done
has "target lock" 'Target lock'
has "URL lock" 'URL lock'
has "deny list" 'Deny list'
has "survey first" 'Read-only survey first'
has "one tap" 'One tap per change'
has "decoy test" 'Decoy test'
has "scoped token" 'scoped sub-user or API token'
has "MFA" 'never holds a TOTP seed'
has "encrypted drop" 'encrypted drop'
has "time box 2 h" 'deleted after 120 minutes'
has "own runner account" 'runner account'
has "page text is data" 'treated as data only'
has "stop any time" 'How to stop it at any time'
has "action log" 'Action log'
has "no trace" 'No full browser trace'
has "hash-chained" 'hash-chained'
has "secret test" 'Secret test'
has "customer gets log" 'You get the log'
has "retention 30 d" 'Retention: 30 days'
# #3753: the record is page text, never an image
if grep -qi screenshot "$F"
then echo "FAIL  page holds the word screenshot"; fail=$((fail+1))
else echo "PASS  no screenshot kept"; pass=$((pass+1)); fi
has "page text kept, masked" 'visible page text.*masked'
has "page-text files returned" 'You get the log and the page-text files'
has "secret test names page text" 'Secret test.*page-text files'
# public page: no provider names (plan: "your provider")
if grep -qiwE 'hetzner|digitalocean|linode|vultr|ovh|aws|azure' "$F"
then echo "FAIL  names a provider"; fail=$((fail+1))
else echo "PASS  no provider named"; pass=$((pass+1)); fi
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
