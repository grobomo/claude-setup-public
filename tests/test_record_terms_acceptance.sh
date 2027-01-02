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
export TERMS_VERSIONS="$T/versions"
echo "v1 $(sha256sum <"$TERMS_PAGE" | cut -d' ' -f1)" >"$TERMS_VERSIONS"
L="$T/log"
rec() { $R --issue "${I:-o/setup-a#1}" --log "${F:-$L}" --line "${LN:-I accept terms ${V:-v1}}" >"$T/out" 2>&1; }

rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$L")" = 1 ] && ok "1 appends one line, exit 0" || bad "1 appends one line"
[ "$(stat -c %a "$L")" = 600 ] && ok "1 mode 0600" || bad "1 mode 0600"
python3 -I - "$L" "$(sha256sum <"$TERMS_PAGE" | cut -d' ' -f1)" <<'PY' && ok "1 fields" || bad "1 fields"
import json, sys
e = json.loads(open(sys.argv[1]).readline())
assert e == {"version": "v1", "sha256": sys.argv[2], "issue": "o/setup-a#1"}, e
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
for bare in '#1' 1 REF-1 'o/r' 'o/r#' 'o/r#x' '/r#1'; do
  I="$bare" rec; rc=$?
  [ $rc = 2 ] && [ "$before" = "$(sha256sum <"$L")" ] && grep -q 'OWNER/REPO#N' "$T/out" && ok "4b bare/odd --issue refused: $bare" || bad "4b $bare"
done
ln -s "$L" "$T/link"
F="$T/link" rec; rc=$?
[ $rc = 2 ] && [ "$(wc -l <"$L")" = 1 ] && ok "5 symlink refused" || bad "5 symlink"
F=.rta-test-log rec; rc=$?
[ $rc = 2 ] && [ ! -e .rta-test-log ] && ok "5 path in repo refused" || bad "5 in repo"
grep -v '^Version:' "$TERMS_PAGE" >"$T/nover.md"
TERMS_PAGE="$T/nover.md" F="$T/other" rec; rc=$?
[ $rc = 2 ] && [ ! -e "$T/other" ] && ok "6 no Version line exit 2" || bad "6 no version"
# #4501: a page whose hash is not pinned for its Version is refused, nothing written
sed 's/^Version: .*/Version: v1 (draft)\n/;s/^Draft\./Drafts./' "$TERMS_PAGE" >"$T/unpinned.md"
TERMS_PAGE="$T/unpinned.md" F="$T/unp" rec; rc=$?
[ $rc = 2 ] && [ ! -e "$T/unp" ] && grep -q 'not pinned' "$T/out" \
  && ok "6b unpinned page exit 2, no log line" || bad "6b unpinned"
TERMS_VERSIONS="$T/none" F="$T/unp2" rec; rc=$?
[ $rc = 2 ] && [ ! -e "$T/unp2" ] && ok "6c missing pin file exit 2" || bad "6c no pin file"
unset TERMS_PAGE TERMS_VERSIONS
sed -n 's/^Version: \(v[^ ]*\).*/\1/p' wiki/legal/terms-and-risks.md >"$T/v"
V=$(cat "$T/v")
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
# #4426: --from USER reads the customer's own comment through a fake gh
cat >"$T/gh" <<'SH'
#!/bin/bash
echo "$*" >>"$FAKE_ARGS"; cat "$FAKE_JSON"
SH
chmod +x "$T/gh"; export GH_CMD="$T/gh" FAKE_ARGS="$T/args"
fr() { FAKE_JSON="$T/c.json" $R --issue "${I:-o/r#5}" --log "${F:-$T/flog}" --from "${U:-cust}" >"$T/out" 2>&1; }
python3 -I - "$T/c.json" <<PY
import json, sys
c = lambda u, b, i, t: {"user": {"login": u}, "body": b, "id": i, "created_at": t}
# the earlier accept is listed last: the entry must still name it
json.dump([c("mgr", "I accept terms $V", 1, "2026-01-01T00:00:00Z"),
           c("cust", "hello", 2, "2026-01-02T00:00:00Z"),
           c("Cust", "I accept terms $V", 9, "2026-03-01T00:00:00Z"),
           c("cust", "I accept terms $V \r\n", 5, "2026-02-01T00:00:00Z")],
          open(sys.argv[1], "w"))
PY
fr; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$T/flog")" = 1 ] && grep -q '"issue": "o/r#5"' "$T/flog" \
  && grep -q 'repos/o/r/issues/5/comments' "$T/args" \
  && ok "10 --from: CRLF + trailing space comment recorded once" || bad "10 from"
python3 -I - "$T/flog" <<'PY' && ok "10b --from entry names the earliest comment" || bad "10b comment ref"
import json, sys
e = json.loads(open(sys.argv[1]).readline())
assert (e["login"], e["comment_id"], e["created_at"]) == ("cust", 5, "2026-02-01T00:00:00Z"), e
PY
fr; [ $? = 0 ] && [ "$(wc -l <"$T/flog")" = 1 ] && ok "10 --from repeat: no second line" || bad "10 repeat"
python3 -I - "$T/c.json" <<PY
import json, sys
json.dump([{"user": {"login": "mgr"}, "body": "I accept terms $V"}], open(sys.argv[1], "w"))
PY
F="$T/f2" fr; rc=$?
[ $rc = 1 ] && [ ! -s "$T/f2" ] && ok "11 same line by another author: exit 1, nothing" || bad "11 other author"
python3 -I - "$T/c.json" <<PY
import json, sys
json.dump([{"user": {"login": "cust"}, "body": "I accept terms $V."}], open(sys.argv[1], "w"))
PY
F="$T/f3" fr; rc=$?
[ $rc = 2 ] && [ ! -s "$T/f3" ] && grep -q "I accept terms $V\\." "$T/out" \
  && grep -q "expected 'I accept terms $V'" "$T/out" \
  && ok "12 trailing period: exit 2, found and expected shown" || bad "12 near miss"
python3 -I - "$T/c.json" <<PY
import json, sys
json.dump([{"user": {"login": "cust"}, "body": "i Accept terms $V"}], open(sys.argv[1], "w"))
PY
F="$T/f4" fr; [ $? = 2 ] && ok "12 case near miss exit 2" || bad "12 case"
$R --issue o/r#5 --log "$T/f5" --from cust --line x >/dev/null 2>&1; [ $? = 2 ] && ok "13 --from with --line refused" || bad "13 both"
echo "$pass passed, $fail failed"; [ $fail = 0 ]
