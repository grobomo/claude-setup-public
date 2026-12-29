#!/bin/bash
# #1237: tools/render-consent: template + profiles. Blanks, missing and
# unused keys, same hash twice, phase 2.2/2.3 items kept, full-control.
cd "$(dirname "$0")/../../.." || exit 1
R=tools/render-consent
L=wiki/legal
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
t() { # t LABEL CMD... : expect success
  local l=$1; shift; if "$@" >/dev/null 2>&1; then ok "$l"; else bad "$l"; fi; }
f() { # f LABEL CMD... : expect failure
  local l=$1; shift; if "$@" >/dev/null 2>&1; then bad "$l"; else ok "$l"; fi; }

t "check renders every profile" $R --check
for p in no-billing full-control; do
  $R $p --text >"$T/$p.md" 2>/dev/null
  if grep -qE '\$[a-z_{]' "$T/$p.md"; then bad "$p: blank left"; else ok "$p: no blanks left"; fi
done
a=$($R no-billing | head -1); b=$($R no-billing | head -1)
[ -n "$a" ] && [ "$a" = "$b" ] && ok "same hash twice" || bad "same hash twice"
v=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' wiki/legal/consent-profiles/no-billing.json)
$R no-billing | tail -1 | grep -qE "^I accept terms no-billing v${v//./\\.} sha256:[0-9a-f]{12}\$" \
  && ok "acceptance line" || bad "acceptance line"
[ "$($R no-billing | tail -1 | sed 's/.*sha256://')" = "$(sha256sum <"$T/no-billing.md" | cut -c1-12)" ] \
  && ok "hash is of the rendered text" || bad "hash is of the rendered text"
[ "$($R full-control | head -1)" != "$a" ] && ok "profiles differ in hash" || bad "profiles differ in hash"
cmp -s "$T/no-billing.md" $L/assisted-setup-consent.md \
  && ok "published page is the no-billing render" || bad "published page stale"
head -5 $L/assisted-setup-consent.md | grep -q 'edit the template or the profile' \
  && ok "generated note on top" || bad "generated note on top"

# missing and unused key (throwaway profile dir)
mkdir "$T/prof"; cp $L/consent-profiles/no-billing.json "$T/prof/"
sed -i '/retention_days/d' "$T/prof/no-billing.json"
f "missing key fails" env CONSENT_PROFILES_DIR="$T/prof" $R no-billing
cp $L/consent-profiles/no-billing.json "$T/prof/"
sed -i 's/"retention_days"/"extra_key": 1, "retention_days"/' "$T/prof/no-billing.json"
f "unused key fails" env CONSENT_PROFILES_DIR="$T/prof" $R no-billing
cp $L/consent-profiles/no-billing.json "$T/prof/"
t "intact copy renders" env CONSENT_PROFILES_DIR="$T/prof" $R no-billing
cp $L/assisted-setup-consent.template.md "$T/tpl.md"; echo 'Extra $nothing_here' >>"$T/tpl.md"
f "blank without key fails" env CONSENT_TEMPLATE="$T/tpl.md" $R no-billing
f "unknown profile fails" $R nope
f "path in profile name fails" $R ../x
echo stale >"$T/page.md"
f "stale published page fails check" env CONSENT_PAGE="$T/page.md" $R --check

# phase 2.2/2.3 items named in no-billing (old test also runs on the page)
for w in 'Target lock' 'URL lock' 'Deny list' 'Decoy test' 'Read-only survey' \
  'One tap' 'TOTP seed' 'encrypted drop' 'runner account' 'Action log' \
  'No full browser trace' 'hash-chained' 'Secret test' 'You get the log' \
  'stop button' 'treated as data only' 'Billing'; do
  grep -q -- "$w" "$T/no-billing.md" && ok "no-billing names: $w" || bad "no-billing names: $w"
done
# stop line (#3864): no leftover plan text, names who stops it, 5 s, links the howto
for f in no-billing full-control; do
  grep -q 'planned: phase 2.3' "$T/$f.md" && bad "$f: stop line has no 'planned' text" || ok "$f: stop line has no 'planned' text"
  grep -q 'operator.*stop button.*within 5 seconds.*profile goes with the container.*credential is deleted in step 12.*7200 s.*assisted-console-run.md' "$T/$f.md" \
    && ok "$f: stop line names who, 5 s, howto" || bad "$f: stop line names who, 5 s, howto"
done
# full-control: billing allowed, always-denied still listed
sec() { awk -v h="$1" '$0 ~ "^## " h {on=1;next} /^## /{on=0} /^These are enforced/{on=0} on' "$T/full-control.md"; }
sec 'What Claude will do' | grep -qi billing && ok "full-control: billing allowed" || bad "full-control: billing allowed"
sec 'What Claude will never do' | grep -qi 'billing' && bad "full-control: billing still denied" || ok "full-control: billing not denied"
for w in 'Delete' 'rebuild' 'reset' 'other server'; do
  sec 'What Claude will never do' | grep -qi -- "$w" && ok "full-control denies: $w" || bad "full-control denies: $w"
done
grep -q "needs the user's yes before first use" "$T/full-control.md" \
  && ok "full-control marked draft" || bad "full-control marked draft"
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
