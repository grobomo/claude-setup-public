#!/bin/bash
# #3603: tools/record-consent-acceptance: line compare, idempotent, private log.
cd "$(dirname "$0")/.." || exit 1
R=tools/record-consent-acceptance
T=$(mktemp -d); trap 'rm -rf "$T" .rca-test-log' EXIT
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
LINE=$(tools/render-consent no-billing | tail -1)
L="$T/log"
rec() { $R --profile "${P:-no-billing}" --issue o/setup-a#1 --log "${F:-$L}" --line "${LN:-$LINE}" >/dev/null 2>&1; }

rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$L")" = 1 ] && ok "1 appends one line, exit 0" || bad "1 appends one line"
[ "$(stat -c %a "$L")" = 600 ] && ok "1 mode 0600" || bad "1 mode 0600"
python3 -I - "$L" "$(tools/render-consent no-billing | head -1)" "$(python3 -I -c 'import json;print(json.load(open("wiki/legal/consent-profiles/no-billing.json"))["version"])')" <<'PY' && ok "1 fields" || bad "1 fields"
import json, sys
e = json.loads(open(sys.argv[1]).readline())
h = sys.argv[2].split(":")[1]
VER = sys.argv[3]
assert e == {"profile": "no-billing", "version": VER, "sha256": h, "issue": "o/setup-a#1"}, e
assert len(h) == 64
PY
rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$L")" = 1 ] && ok "2 repeat appends nothing, exit 0" || bad "2 repeat"
before=$(sha256sum <"$L")
LN="${LINE%?}X" rec; rc=$?
[ $rc = 2 ] && [ "$before" = "$(sha256sum <"$L")" ] && ok "3 changed char: exit 2, unchanged" || bad "3 changed char"
ln -s "$L" "$T/link"
F="$T/link" rec; rc=$?
[ $rc = 2 ] && [ "$(wc -l <"$L")" = 1 ] && ok "4 symlink refused" || bad "4 symlink"
F=.rca-test-log rec; rc=$?
[ $rc = 2 ] && [ ! -e .rca-test-log ] && ok "4 path in repo refused" || bad "4 in repo"
P=nope F="$T/other" rec; rc=$?
[ $rc = 2 ] && [ ! -e "$T/other" ] && ok "5 unknown profile exit 2" || bad "5 unknown profile"
M="$T/m"; : >"$M"; chmod 600 "$M"
F="$M" rec; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$M")" = 1 ] && ok "6 existing 0600 log gets its line" || bad "6 existing 0600"
for md in 644 640 602; do
  W="$T/w$md"; : >"$W"; chmod $md "$W"
  err=$($R --profile no-billing --issue o/setup-a#1 --log "$W" --line "$LINE" 2>&1 >/dev/null); rc=$?
  [ $rc = 2 ] && [ ! -s "$W" ] && [ "$(stat -c %a "$W")" = $md ] && case $err in *0$md*) true;; *) false;; esac \
    && ok "7 existing mode $md: exit 2, no line, mode on stderr" || bad "7 mode $md"
done
for bare in '#1' REF-1 'o/r'; do
  $R --profile no-billing --issue "$bare" --log "$T/bare.log" --line "$LINE" >"$T/bare.out" 2>&1; rc=$?
  [ $rc = 2 ] && [ ! -e "$T/bare.log" ] && grep -q 'OWNER/REPO#N' "$T/bare.out" && ok "8 bare --issue refused: $bare" || bad "8 $bare"
done
# #4740: --from USER reads the customer's own comment through a fake gh
G="$T/gh"; CJ="$T/comments.json"
cat >"$G" <<'SH'
#!/bin/bash
[ "$1 $2" = "api --paginate" ] && [ "$3" = "repos/o/setup-a/issues/1/comments" ] || exit 9
cat "$CJ"
SH
chmod +x "$G"
mkcj() { python3 -I - "$1" "$2" >"$CJ" <<'PY'
import json, sys
print(json.dumps([{"id": 7, "user": {"login": "other"}, "body": sys.argv[1], "created_at": "2026-01-01T00:00:00Z"},
                  {"id": 8, "user": {"login": "Cust"}, "body": sys.argv[2], "created_at": "2026-01-02T03:04:05Z"}]))
PY
}
frm() { GH_CMD="$G" CJ="$CJ" $R --profile no-billing --issue o/setup-a#1 --log "${F:-$T/flog}" --from "${U:-cust}" >"$T/f.out" 2>&1; }
mkcj "x" "  $LINE  "
frm; rc=$?
python3 -I - "$T/flog" <<'PY' && [ $rc = 0 ] && ok "9 --from: recorded with login, comment_id, created_at" || bad "9 --from record"
import json, sys
e = json.loads(open(sys.argv[1]).readline())
assert e["login"] == "Cust" and e["comment_id"] == 8 and e["created_at"] == "2026-01-02T03:04:05Z", e
assert e["profile"] == "no-billing" and e["issue"] == "o/setup-a#1" and len(e["sha256"]) == 64, e
PY
frm; rc=$?
[ $rc = 0 ] && [ "$(wc -l <"$T/flog")" = 1 ] && ok "9 --from repeat appends nothing" || bad "9 --from repeat"
mkcj "$LINE" "thanks"
F="$T/flog2" frm; rc=$?
[ $rc = 1 ] && [ ! -s "$T/flog2" ] && ok "10 same line by another login: exit 1, nothing written" || bad "10 other login"
mkcj "x" "$LINE."
F="$T/flog3" frm; rc=$?
[ $rc = 2 ] && [ ! -s "$T/flog3" ] && grep -q "expected" "$T/f.out" && grep -qF "$LINE" "$T/f.out" && ok "11 trailing period: exit 2, both texts shown" || bad "11 near miss"
$R --profile no-billing --issue o/setup-a#1 --log "$T/flog4" --from cust --line "$LINE" >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && [ ! -e "$T/flog4" ] && ok "12 --from with --line: exit 2" || bad "12 both"
echo "$pass passed, $fail failed"; [ $fail = 0 ]
