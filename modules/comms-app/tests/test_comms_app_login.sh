#!/bin/bash
# Login gate for comms-app (#261). Real server on a free port,
# real totp-verify.py, fixed clock (TOTP_NOW). No network.
# shellcheck disable=SC2016,SC2034,SC2086  # check() evals single-quoted tests; $U is a URL with a numeric port
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/serve-comms-app.py
V=$D/../security/totp/totp-verify.py
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# shellcheck source=/dev/null
. "$D/tests/lib/free_port.sh"
SECRET=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP
printf '%s\n' "$SECRET" > "$T/secret"; chmod 600 "$T/secret"
export TOTP_NOW=1800000000
# code for step offset $1 (-1, 0, 1) around TOTP_NOW
code() { python3 -I - "$V" "$SECRET" "$1" <<'P'
import base64, importlib.util, os, sys
sp = importlib.util.spec_from_file_location("v", sys.argv[1]); v = importlib.util.module_from_spec(sp); sp.loader.exec_module(v)
key = base64.b32decode(sys.argv[2]); print(v.hotp(key, int(int(os.environ["TOTP_NOW"]) // 30) + int(sys.argv[3])))
P
}
mkdir -p "$T/st"
start() { # extra env as args
  P=$(free_port); U=http://127.0.0.1:$P
  env COMMS_REPO=o/r BIND=127.0.0.1 PORT="$P" STATE_DIR="$T/st" GH=true "$@" \
    python3 -I "$S" > "$T/log" 2>&1 & PID=$!
  for _ in $(seq 20); do curl -s -o /dev/null $U/login && break; sleep 0.3; done
}
stop() { kill $PID 2>/dev/null; wait $PID 2>/dev/null; }
st() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
post() { curl -s -i -d "code=$1" "${@:2}" $U/api/login; }
# #1173: count lines holding token $1 in files $2...; -F -e so a
# token that starts with "-" (urlsafe base64, 1 in 64) is not an option
ntok() { cat "${@:2}" 2>/dev/null | grep -c -F -e "$1"; }
printf 'a\n-Xtok\n' > "$T/neg"
out=$(ntok -Xtok "$T/neg")$(ntok -Ynone "$T/neg")
check "L25 token count works for a token starting with -" '[ "$out" = 10 ]'

start LOGIN_SECRET_FILE=$T/secret LOGIN_IDLE_SECS=6
out=$(st -H 'Accept: text/html' $U/)$(st $U/)
check "L1 no cookie: page asks to log in (303), API-style 401" '[ "$out" = 303401 ]'
out=$(curl -s -i -H 'Accept: text/html' $U/ | grep -i '^location:')
check "L2 redirect goes to /login" '[[ "$out" == *"/login"* ]]'
# every route named in the source is closed without a cookie
paths=$(grep -oE 'p == "/[^"]+"' "$S" | cut -d'"' -f2 | sort -u; grep -oE '"/api/[a-z-]+"' "$S" | tr -d '"' | sort -u)
bad=""; n=0
for p in $paths /nope /api/img/x.png /wiki/index.html /api/issue/1 /api/md/a.md; do
  [ "$p" = /login ] && continue
  n=$((n+1)); c=$(st $U$p); [ "$c" = 401 ] || bad="$bad $p=$c"
  c=$(st -d '{}' -H 'Content-Type: application/json' $U$p); [ "$c" = 401 ] || [ "$p" = /api/login ] || bad="$bad POST$p=$c"
done
out="$bad"; check "L3 all $n routes (GET and POST) answer 401 without a cookie" '[ -z "$bad" ] && [ "$n" -gt 20 ]'
out=$(curl -s -i $U/login)
check "L4 /login open: form posts to /api/login, CSP has form-action" '[[ "$out" == *"200 OK"* && "$out" == *"action=\"/api/login\""* && "$out" == *"form-action '"'"'self'"'"'"* ]]'
out=$(post 000000)
check "L5 wrong code: 401, no cookie" '[[ "$out" == *" 401 "* && "$out" != *"Set-Cookie"* ]]'
out=$(post "$(code -1)" -H 'Origin: http://evil.example')
check "L6 login from another origin refused (403)" '[[ "$out" == *" 403 "* && "$out" != *"Set-Cookie"* ]]'
C1=$(code -1)
out=$(post "$C1"); CK=$(echo "$out" | sed -n 's/^[Ss]et-[Cc]ookie: comms_session=\([^;]*\);.*/\1/p' | tr -d '\r')
check "L7 right code: 303 and a cookie with HttpOnly, SameSite=Strict, Secure" '[[ "$out" == *" 303 "* && -n "$CK" && "$out" == *"HttpOnly"* && "$out" == *"SameSite=Strict"* && "$out" == *"Secure"* ]]'
out=$(post "$C1")
check "L8 same code again is a replay: refused" '[[ "$out" == *" 401 "* && "$out" != *"Set-Cookie"* ]]'
out=$(st -H "Cookie: comms_session=$CK" $U/)$(st -H "Cookie: comms_session=${CK}x" $U/)$(st -H 'Cookie: comms_session=' $U/)
check "L9 cookie opens the app; changed or empty cookie does not" '[ "$out" = 200401401 ]'
out=$(st -H "Cookie: comms_session=$CK" -d '{"token":"bad"}' -H 'Content-Type: application/json' $U/api/reply)
check "L10 with cookie a POST gets past the gate (then 403 on the app token)" '[ "$out" = 403 ]'
SF=$T/st/login-sessions.json
H=$(printf %s "$CK" | sha256sum | cut -d' ' -f1)
check "L11 session file: mode 600, SHA-256 of token only, never the token" '[ "$(stat -c %a $SF)" = 600 ] && grep -q "$H" $SF && [ "$(ntok "$CK" $SF)" = 0 ]'
stop; start LOGIN_SECRET_FILE=$T/secret LOGIN_IDLE_SECS=6
out=$(st -H "Cookie: comms_session=$CK" $U/)
check "L12 restart keeps the session" '[ "$out" = 200 ]'
sleep 7
out=$(st -H "Cookie: comms_session=$CK" $U/)
check "L13 idle past the limit: session expired" '[ "$out" = 401 ]'
out=$(cat "$T/log" "$T/st/app-audit.jsonl" 2>/dev/null)
check "L14 audit has login lines; no code or cookie in log or audit" '[[ "$out" == *"login ok"* && "$out" == *"login bad"* && "$out" != *"$C1"* && "$out" != *"$CK"* ]]'
# #1127: logout route, button, audit line
out=$(post "$(code 0)"); CK2=$(echo "$out" | sed -n 's/^[Ss]et-[Cc]ookie: comms_session=\([^;]*\);.*/\1/p' | tr -d '\r')
page=$(curl -s -H "Cookie: comms_session=$CK2" $U/)
TK=$(echo "$page" | sed -n 's/.*data-token="\([^"]*\)".*/\1/p' | head -1)
check "L19 settings has the log out button when the gate is on" '[[ "$page" == *"id=\"logout\""* && -n "$TK" ]]'
JH='Content-Type: application/json'
out=$(curl -s -i -H "Cookie: comms_session=$CK2" -H "$JH" -d '{"token":"bad"}' $U/api/logout)
check "L20 logout with a wrong app token: 403, session lives" '[[ "$out" == *" 403 "* ]] && [ "$(st -H "Cookie: comms_session=$CK2" $U/)" = 200 ]'
out=$(curl -s -i -H "Cookie: comms_session=$CK2" -H "$JH" -d "{\"token\":\"$TK\"}" $U/api/logout)
check "L21 logout: 200 and the cookie is cleared (Max-Age=0)" '[[ "$out" == *" 200 "* && "$out" == *"comms_session=;"* && "$out" == *"Max-Age=0"* ]]'
out=$(st -H "Cookie: comms_session=$CK2" $U/)$(st -H "Cookie: comms_session=$CK2" -H "$JH" -d "{\"token\":\"$TK\"}" $U/api/logout)
check "L22 after logout the old cookie gets 401 on a page and on a second logout" '[ "$out" = 401401 ]'
out=$(grep -c '"logout"' "$T/st/app-audit.jsonl")$(ntok "$CK2" "$T/log" "$T/st/app-audit.jsonl")
check "L23 audit has one logout line; no cookie in log or audit" '[ "$out" = 10 ]'
for _ in 1 2 3 4 5; do out=$(post 000000); done
out=$(post "$(code 0)")
check "L15 5 wrong codes lock logins: even the right code gets 429" '[[ "$out" == *" 429 "* && "$out" != *"Set-Cookie"* ]]'
stop
# fail closed: secret readable by others, or missing
chmod 644 "$T/secret"; start LOGIN_SECRET_FILE=$T/secret
out=$(post "$(code 1)")
check "L16 unsafe secret file: login refused (503), no cookie" '[[ "$out" == *" 503 "* && "$out" != *"Set-Cookie"* ]]'
stop; start LOGIN_SECRET_FILE=$T/missing
out=$(post "$(code 1)")$(st $U/)
check "L17 missing secret: still gated, login refused" '[[ "$out" == *" 503 "* && "$out" == *401 ]]'
stop
# off by default: no variable, app open as before
start
out=$(st $U/)$(st $U/login)
check "L18 gate off without LOGIN_SECRET_FILE (the old behaviour); /login is 404" '[ "$out" = 200404 ]'
out=$(curl -s $U/ | grep -c 'id="logout"')$(st -d '{}' -H 'Content-Type: application/json' $U/api/logout)
check "L24 gate off: no log out button, logout route 403/404 (nothing to end)" '[ "$out" = 0403 ] || [ "$out" = 0404 ]'
stop
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
