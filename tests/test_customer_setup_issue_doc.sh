#!/usr/bin/env bash
# #3611: wiki/howto/customer-setup-issue.md keeps its parts: an Index
# line; an opening-text block whose first line names OWNER (as the
# quickstart OWNER step does); the terms line 'I accept terms vN'
# (quickstart wording; N read from TERMS_PAGE); the consent line 'I accept terms PROFILE
# vVERSION sha256:FIRST12' (new-customer-deploy wording); a
# stuck-point form (step number, message in words); the private-place
# line; code lines <= 38 columns; no IP outside the documentation
# ranges; (#3652) the send-back lines part. PAGE overrides the page (mutations).
# Usage: bash tests/test_customer_setup_issue_doc.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-setup-issue.md}
QS=$D/wiki/howto/customer-quickstart.md
PLAN=$D/wiki/plans/new-customer-deploy.md
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
chk() { # chk NAME CMD...
  local n=$1; shift
  if "$@"; then ok "$n"; else bad "$n"; fi
}
# first fenced block after the heading $1
block() { awk -v h="$1" '$0==h{s=1} s&&/^```/{if(b)exit; b=1; next} s&&b{print}' "$PAGE"; }

chk "index line" grep -q '^<!-- Index: ' "$PAGE"
first=$(block "## Opening text" | head -1)
chk "opening block first line names OWNER" \
  bash -c '[[ $1 == *OWNER* ]]' _ "$first"
chk "quickstart still has the OWNER step" \
  grep -q 'B=OWNER/claude-setup-public' "$QS"
# #3831: N comes from the terms page, never hard-coded
TERMS_PAGE=${TERMS_PAGE:-$D/wiki/legal/terms-and-risks.md}
N=$(sed -n 's/^Version: v\([0-9][0-9]*\).*/\1/p' "$TERMS_PAGE" | head -1)
open=$(block '## Opening text')
chk "terms page has a 'Version: vN' line" test -n "$N"
chk "setup issue page: Version: N (terms page)" \
  grep -qx "Version: ${N:-?}" <<<"$open"
chk "setup issue page: I accept terms vN (terms page)" \
  grep -qx "I accept terms v${N:-?}" <<<"$open"
chk "quickstart: I accept terms vN (terms page)" \
  grep -q "I accept terms v${N:-?}" "$QS"
chk "consent line in plan" grep -q 'I accept terms PROFILE vVERSION sha256:FIRST12' "$PLAN"
chk "consent line on page" \
  grep -q '`I accept terms PROFILE vVERSION sha256:FIRST12`' "$PAGE"
# #4569: the opening block links the quickstart and the terms
chk "opening block: Quickstart: QUICKSTART_LINK line" \
  grep -qx 'Quickstart: QUICKSTART_LINK' <<<"$open"
chk "opening block: Terms: TERMS_LINK line" \
  grep -qx 'Terms: TERMS_LINK' <<<"$open"
chk "fill-in sentence: both words, fixed commit, never main" \
  grep -q 'Replace QUICKSTART_LINK and TERMS_LINK.*fixed commit, never `main`' "$PAGE"
stuck=$(block "## When the customer is stuck")
chk "stuck form has step number" grep -q 'step N' <<<"$stuck"
chk "stuck form has the message in words" grep -q 'in my words' <<<"$stuck"
chk "stuck text bans keys, passwords, IPs" \
  grep -qi 'keys, passwords or IP addresses' "$PAGE"
chk "private place line" \
  grep -q 'private place per customer, never the public repo' "$PAGE"
long=$(awk '/^```/ {b=!b; next} b && length($0) > 38 {print length($0)": "$0}' "$PAGE")
chk "code lines fit 38 columns${long:+: $long}" test -z "$long"
# IPv4 outside 192.0.2/24, 198.51.100/24, 203.0.113/24
badip=$(grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' "$PAGE" |
  grep -vE '^(192\.0\.2|198\.51\.100|203\.0\.113)\.' || true)
chk "no IP outside documentation ranges${badip:+: $badip}" test -z "$badip"

# #3652: the lines the customer sends back
CR=$D/modules/console-runner
lines=$(block "## Assisted run: the lines you send back")
chk "send-back block has the survey line" grep -qx 'survey ok ID HASH12' <<<"$lines"
chk "send-back block has the change line" grep -qx 'change done ID HASH12' <<<"$lines"
chk "send-back text: check ID, IP and hostname" \
  grep -q 'names your server ID, IP and hostname' "$PAGE"
chk "send-back text: survey line unchanged, before any change session" \
  grep -q 'survey ok. line back unchanged, before any change session' "$PAGE"
chk "send-back text: change line the same way" \
  grep -q 'change done. line back the same way' "$PAGE"
chk "send-back text: one changed character stops it" \
  grep -q 'one changed character stops the change session with nothing done' "$PAGE"
chk "survey_summary.py holds survey ok" grep -q 'survey ok' "$CR/survey_summary.py"
chk "change_summary.py holds change done" grep -q 'change done' "$CR/change_summary.py"

# #3721: record commands for the terms line and the consent line
acc=$(awk '/^## Accepting the terms/{s=1;next} /^## /{s=0} s' "$PAGE")
for t in record-terms-acceptance record-consent-acceptance; do
  blk=$(awk -v t="$t" '/^```/{if(b){if(h)printf "%s",buf;h=0;b=0}else{b=1;buf=""};next} b{ if(index($0,"tools/" t)==1)h=1; buf=buf $0 "\n" }' <<<"$acc")
  chk "$t block runs the tool" grep -q "^tools/$t" <<<"$blk"
  for f in --issue --log --from; do
    chk "$t block has $f, tool knows it" \
      bash -c 'grep -q -- "$1" <<<"$2" && grep -q -- "$1" "$3"' _ "$f" "$blk" "$D/tools/$t"
  done
  chk "$t block has no --line" bash -c '! grep -q -- --line <<<"$1"' _ "$blk"
  chk "$t block log is outside the repo" grep -q -- '--log /PRIVATE/' <<<"$blk"
done
chk "consent block has --profile, tool knows it" \
  bash -c 'grep -q -- --profile <<<"$1" && grep -q -- --profile "$2"' _ \
  "$(grep -A4 '^tools/record-consent-acceptance' <<<"$acc")" "$D/tools/record-consent-acceptance"
chk "legal README lists record-terms-acceptance" \
  grep -q 'tools/record-terms-acceptance' "$D/wiki/legal/README.md"

# #4405: private repo per customer, invite, Check and Undo
DEL=$D/wiki/howto/customer-deletion-request.md
part=$(awk '/^## Give the customer a private place/{s=1;next} /^## /{s=0} s' "$PAGE")
chk "private-place part: repo create box" grep -q '^gh repo create OWNER/setup-CUSTOMER' <<<"$part"
chk "private-place part: invite box" grep -q 'collaborators/USER' <<<"$part"
chk "private-place part: Check lines" bash -c '[ $(grep -c "^Check:" <<<"$1") -ge 2 ]' _ "$part"
chk "private-place part: Undo removes collaborator" grep -q 'X DELETE' <<<"$part"
chk "private-place part: before Opening text" bash -c 'a=$(grep -n "^## Give the customer" "$1"|cut -d: -f1); b=$(grep -n "^## Opening text" "$1"|cut -d: -f1); [ "$a" -lt "$b" ]' _ "$PAGE"
# #4730: each gh api box passes the endpoint as ONE argument
stub=$(mktemp -d)
trap 'rm -rf "$stub"' EXIT
printf '#!/bin/bash\nprintf "%%s\\n" "$@"\n' > "$stub/gh"
chmod +x "$stub/gh"
api_args() { # api_args METHOD: run the box with that method, print args
  awk -v m="$1" '/^```/{if(b){b=0;if(hit)print buf;buf="";hit=0;next}b=1;next}
    b{buf=buf $0 "\n"; if($0 ~ "^gh api -X " m " ")hit=1}' <<<"$part" |
    env -i PATH="$stub:/usr/bin:/bin" bash
}
for m in PUT DELETE; do
  want=$(printf 'api\n-X\n%s\nrepos/OWNER/setup-CUSTOMER/collaborators/USER' "$m")
  chk "private-place part: $m endpoint is one argument" \
    bash -c '[ "$1" = "$2" ]' _ "$(api_args "$m")" "$want"
done
rm -rf "$stub"
chk "quickstart: accept the GitHub invite first" grep -q 'accept the GitHub invite' "$QS"
chk "deletion how-to: setup issue not on the board" \
  bash -c '! grep -A2 "Setup issue" "$1" | grep -qi "board"' _ "$DEL"
chk "deletion how-to: collaborator removal" grep -q 'collaborator invite removed' "$DEL"
chk "decision 0304 exists" test -f "$D/wiki/decisions/0304-customer-setup-repo.md"

echo "fails: $fails"
[ "$fails" -eq 0 ]
