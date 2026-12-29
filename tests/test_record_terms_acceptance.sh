#!/bin/bash
# #3608: tools/record-terms-acceptance: version compare, idempotent, private log.
cd "$(dirname "$0")/.." || exit 1
R=tools/record-terms-acceptance
T=$(mktemp -d); trap 'rm -rf "$T" .rta-test-log' EXIT
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
sed 's/^Version: .*/Version: v1 (draft)/' wiki/legal/terms-and-risks.md >"$T/page.md"
export TERMS_PAGE="$T/page.md"
L="$T/log"
rec() { $R --issue "${I:-REF-1}" --log "${F:-$L}" --line "${LN:-I accept terms v1}" >"$T/out" 2>&1; }

rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$L")" = 1 ] && ok "1 appends one line, exit 0" || bad "1 appends one line"
[ "$(stat -c %a "$L")" = 600 ] && ok "1 mode 0600" || bad "1 mode 0600"
python3 -I - "$L" "$(sha256sum <"$TERMS_PAGE" | cut -d' ' -f1)" <<'PY' && ok "1 fields" || bad "1 fields"
import json, sys
e = json.loads(open(sys.argv[1]).readline())
assert e == {"version": "v1", "sha256": sys.argv[2], "issue": "REF-1"}, e
assert len(e["sha256"]) == 64
PY
rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$L")" = 1 ] && grep -q 'already recorded' "$T/out" \
  && ok "2 repeat: already recorded, no line" || bad "2 repeat"
before=$(sha256sum <"$L")
for ln in "I accept terms v2" "I accept terms v1 please" \
          "I accept terms full-control v1 sha256:0123456789ab"; do
  LN="$ln" rec; rc=$?
  [ $rc = 2 ] && [ "$before" = "$(sha256sum <"$L")" ] && ok "3 refused: $ln" || bad "3 refused: $ln"
done
I='bad issue!' rec; rc=$?
[ $rc = 2 ] && [ "$before" = "$(sha256sum <"$L")" ] && ok "4 bad --issue exit 2" || bad "4 bad issue"
ln -s "$L" "$T/link"
F="$T/link" rec; rc=$?
[ $rc = 2 ] && [ "$(wc -l <"$L")" = 1 ] && ok "5 symlink refused" || bad "5 symlink"
F=.rta-test-log rec; rc=$?
[ $rc = 2 ] && [ ! -e .rta-test-log ] && ok "5 path in repo refused" || bad "5 in repo"
grep -v '^Version:' "$TERMS_PAGE" >"$T/nover.md"
TERMS_PAGE="$T/nover.md" F="$T/other" rec; rc=$?
[ $rc = 2 ] && [ ! -e "$T/other" ] && ok "6 no Version line exit 2" || bad "6 no version"
unset TERMS_PAGE
sed -n 's/^Version: \(v[^ ]*\).*/\1/p' wiki/legal/terms-and-risks.md >"$T/v"
F="$T/def" LN="I accept terms $(cat "$T/v")" rec; rc=$?
[ $rc = 0 ] && grep -q "\"version\": \"$(cat "$T/v")\"" "$T/def" \
  && ok "7 default page is wiki/legal/terms-and-risks.md" || bad "7 default page"
# #3948: an existing log with group/other bits is refused, bytes unchanged
for m in 644 640 604; do
  P="$T/m$m";
  printf 'x\n' >"$P"; chmod $m "$P"; b=$(sha256sum <"$P")
  F="$P" rec; rc=$?
  [ $rc = 2 ] && grep -q "mode is 0$m" "$T/out" && [ "$b" = "$(sha256sum <"$P")" ] \
    && ok "8 existing log mode $m refused, bytes unchanged" || bad "8 mode $m"
done
P="$T/m600"; : >"$P"; chmod 600 "$P"
F="$P" rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$P")" = 1 ] && ok "9 existing 0600 log records" || bad "9 0600"
echo "$pass passed, $fail failed"; [ $fail = 0 ]
