#!/usr/bin/env bash
# #3650: tools/check-console-provider accepts the fake profile and
# refuses each bad edit with one line naming the key; the guide
# wiki/howto/console-provider-profile.md has an Index line, one
# part per key, a private-wiki part, code lines <= 38 columns, no
# IP. PAGE overrides the page, TOOL the tool (mutations).
# Usage: bash tests/test_check_console_provider.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/console-provider-profile.md}
TOOL=${TOOL:-$D/tools/check-console-provider}
P=$D/modules/console-runner/providers/fake-console.json
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
chk() { local n=$1; shift; if "$@"; then ok "$n"; else bad "$n"; fi; }

out=$(python3 -I "$TOOL" "$P"); rc=$?
chk "fake profile ok" bash -c '[ $1 = 0 ] && [[ $2 == "profile ok fake-console "* ]] && [ "$(wc -l <<<"$2")" = 1 ]' _ $rc "$out"
before=$(find "$T" "$D/modules/console-runner/providers" | wc -l)

# bad NAME WORD PYEXPR: edit the profile with PYEXPR (on p), expect
# exit 2 and one line containing WORD
bad_case() {
  local n=$1 w=$2 e=$3
  python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1])); exec(sys.argv[3])
json.dump(p, open(sys.argv[2], "w"))' "$P" "$T/p.json" "$e"
  local o rc
  o=$(python3 -I "$TOOL" "$T/p.json"); rc=$?
  if [ $rc = 2 ] && [ "$(wc -l <<<"$o")" = 1 ] && [[ $o == *"$w"* ]]; then
    ok "$n"; else bad "$n (rc=$rc: $o)"; fi
}
bad_case "missing key" "missing key: net_allow" 'del p["net_allow"]'
bad_case "unknown key" "unknown key: extra" 'p["extra"] = 1'
bad_case "server_url no id" "server_url has no {server_id}" 'p["server_url"] = "{base}/servers"'
bad_case "allow_pages no id" "allow_pages entry has no {server_id}" 'p["allow_pages"] = ["{base}/servers$"]'
bad_case "allow_pages no \$" "allow_pages entry does not end in" 'p["allow_pages"] = ["{base}/s/{server_id}"]'
bad_case "bad regex" "invalid regex after fill" 'p["net_allow"] = ["{base}/(x"]'
bad_case "empty deny_labels" "deny_labels" 'p["deny_labels"] = []'
bad_case "target_keys other" "target_keys" 'p["target_keys"] = ["server_id", "ip", "mac"]'
bad_case "target_keys short" "target_keys" 'p["target_keys"] = ["server_id"]'
bad_case "add_ssh_key no label" "add_ssh_key has no label" 'del p["add_ssh_key"]["label"]'
bad_case "add_ssh_key no field" "add_ssh_key has no field" 'del p["add_ssh_key"]["field"]'

LO='p["logout_url"] = "{base}/logout"'
ok_case() {
  local n=$1 e=$2 o rc
  python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1])); exec(sys.argv[3])
json.dump(p, open(sys.argv[2], "w"))' "$P" "$T/p.json" "$e"
  o=$(python3 -I "$TOOL" "$T/p.json"); rc=$?
  if [ $rc = 0 ]; then ok "$n"; else bad "$n (rc=$rc: $o)"; fi
}
ok_case "logout_url matches net_allow" "$LO"'; p["net_allow"].append("{base}/logout")'
bad_case "logout_url no base" "logout_url" 'p["logout_url"] = "/logout"; p["net_allow"].append("/logout")'
bad_case "logout_url not in net_allow" "logout_url" "$LO"
bad_case "logout_url not a string" "logout_url" 'p["logout_url"] = 5'
chk "shipped sign_in equals fake console" python3 -I -c '
import json, sys
sys.path.insert(0, sys.argv[2] + "/modules/console-runner")
import fake_console as f
s = json.load(open(sys.argv[1]))["sign_in"]
assert s["page"] == "{base}/signin"
assert [s["label"]] + s["deny_labels"] == f.SIGNIN_BUTTONS, s' "$P" "$D"
ok_case "no logout_url" 'pass'

SI='p["net_allow"].append("{base}/si"); p["sign_in"] = {"page": "{base}/si", "user_field": "u", "password_field": "pw", "label": "Sign in", "deny_labels": ["Forgot"], "mfa_wait_s": 120}'
ok_case "full sign_in" "$SI"
bad_case "sign_in not an object" "sign_in" 'p["sign_in"] = "yes"'
bad_case "sign_in no page" "sign_in" "$SI"'; del p["sign_in"]["page"]'
bad_case "sign_in page no base" "sign_in" "$SI"'; p["sign_in"]["page"] = "/si"'
bad_case "sign_in page not in net_allow" "sign_in" "$SI"'; p["sign_in"]["page"] = "{base}/other"'
bad_case "sign_in page not a string" "sign_in" "$SI"'; p["sign_in"]["page"] = 5'
bad_case "sign_in no label" "sign_in" "$SI"'; del p["sign_in"]["label"]'
bad_case "sign_in label in deny" "sign_in" "$SI"'; p["sign_in"]["deny_labels"].append("sign IN")'
bad_case "sign_in empty deny" "sign_in" "$SI"'; p["sign_in"]["deny_labels"] = []'
bad_case "sign_in same fields" "sign_in" "$SI"'; p["sign_in"]["user_field"] = "pw"'
bad_case "sign_in mfa 0" "sign_in" "$SI"'; p["sign_in"]["mfa_wait_s"] = 0'
bad_case "sign_in mfa 901" "sign_in" "$SI"'; p["sign_in"]["mfa_wait_s"] = 901'
bad_case "sign_in mfa bool" "sign_in" "$SI"'; p["sign_in"]["mfa_wait_s"] = True'

# terms_review gate (#4645)
bad_case "sign_in with no terms_review" "terms_review missing" 'del p["terms_review"]'
bad_case "terms_review point 2 missing" "lacks point 2" 'p["terms_review"]["yes"] = [1, 3, 4, 5, 6, 7]'
bad_case "terms_review point 7 missing" "lacks point 7" 'p["terms_review"]["yes"] = [1, 2, 3, 6]'
bad_case "terms_review bad date" "date" 'p["terms_review"]["date"] = "2026-13-40"'
bad_case "terms_review date format" "date" 'p["terms_review"]["date"] = "31/12/2026"'
bad_case "terms_review http url" "https URL" 'p["terms_review"]["url"] = "http://console.invalid/terms"'
bad_case "terms_review yes not a list" "yes" 'p["terms_review"]["yes"] = "all"'
bad_case "terms_review yes has a bool" "yes" 'p["terms_review"]["yes"] = [1, 2, 3, 6, 7, True, 9]'
bad_case "terms_review unknown key" "unknown key" 'p["terms_review"]["x"] = 1'
bad_case "terms_review not an object" "terms_review" 'p["terms_review"] = "yes"'
ok_case "points 4 and 5 stay advisory" 'p["terms_review"]["yes"] = [1, 2, 3, 6, 7]'
ok_case "no sign_in, no terms_review" 'del p["sign_in"]; del p["terms_review"]'
bad_case "no sign_in, bad terms_review" "terms_review" 'del p["sign_in"]; p["terms_review"]["yes"] = []'

o=$(python3 -I "$TOOL" "$T/none.json"); rc=$?
chk "unreadable file exits 2" test $rc = 2
after=$(find "$T" "$D/modules/console-runner/providers" | wc -l)
chk "no file written" test "$before" -le "$after"

chk "index line" grep -q '^<!-- Index: ' "$PAGE"
for k in provider server_url allow_pages net_allow deny_labels target_keys add_ssh_key; do
  chk "part $k" grep -q "^## \`$k\`$" "$PAGE"
done
chk "part logout_url" grep -q "^## \`logout_url\`" "$PAGE"
chk "part sign_in" grep -q "^## \`sign_in\`" "$PAGE"
chk "part terms_review" grep -q "^## \`terms_review\`" "$PAGE"
chk "private wiki part" bash -c 'grep -A3 "^## Keep the real profile private" "$1" | grep -q "private wiki"' _ "$PAGE"
chk "code lines <= 38" bash -c '! awk "/^\`\`\`/{f=!f;next} f && length>38{bad=1} END{exit !bad}" "$1"' _ "$PAGE"
chk "no IP" bash -c '! grep -Eq "[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+" "$1"' _ "$PAGE"
chk "names the tool" grep -q 'tools/check-console-provider' "$PAGE"
[ $fails = 0 ] && echo "all ok"
exit $((fails > 0))
