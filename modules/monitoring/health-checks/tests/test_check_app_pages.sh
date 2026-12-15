#!/bin/sh
# Tests for checks/check-app-pages.sh (#528): a fake screenshot
# command and a fake claude on PATH. No browser, no real model call.
# Usage: sh modules/monitoring/health-checks/tests/test_check_app_pages.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-app-pages.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/bin"
# fake shot: SHOT URL DIR -> two PNG files (or none if $T/noshot)
cat > "$T/shot" <<SH
#!/bin/sh
[ -f "$T/noshot" ] && { echo "no playwright"; exit 2; }
[ -f "$T/skip" ] && { echo "starting"; echo "skipped: no image x"; exit 3; }
[ -f "$T/shotline" ] && echo "7 pages, peak RAM 300 MB, 9 s"
echo "\$1" > "$T/shot.url"; : > "\$2/list.png"; : > "\$2/chat.png"
SH
# fake claude: logs its args, prints the JSON that $T/reply holds
cat > "$T/bin/claude" <<SH
#!/bin/sh
printf '%s\n' "\$@" > "$T/claude.args"; pwd > "$T/claude.cwd"
ls > "$T/claude.ls"; cat "$T/reply"
SH
chmod +x "$T/shot" "$T/bin/claude"
PATH="$T/bin:$PATH"; unset CLAUDE_BIN
export PATH APP_PAGES_SHOT="$T/shot" SCOPE_CMD="" HEALTH_STATE="$T/st"
export STATE_DIR="$T/state"; mkdir -p "$STATE_DIR"
U=http://127.0.0.1:1
fails=0
t() { # name want_rc want_text [url]
  set +e; out=$("$S" "${4-$U}" 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
ok() { # name: a check on the files left by the last run
  if [ "$2" ]; then echo "ok   $1"
  else echo "FAIL $1"; fails=$((fails+1)); fi
}
reply() { # TEXT: the JSON reply of the fake claude
  printf '{"result":"%s","total_cost_usd":0.0123,"is_error":false}' \
    "$1" > "$T/reply"
}
reply "OK"
t "1 OK -> rc 0" 0 "app pages look ok (2 pages, haiku \$0.012)"
ok "1b shot got the URL" "$(grep -x "$U" "$T/shot.url")"
ok "1c haiku model" "$(grep -A1 -x -- --model "$T/claude.args" | grep -x haiku)"
ok "1d read-only tools" "$(grep -A1 -x -- --tools "$T/claude.args" | grep -x 'Read,Grep,Glob')"
ok "1e claude runs in the shots dir" "$(grep -x list.png "$T/claude.ls")"
ok "1f cost logged" "$(grep ' app-pages haiku 0.0123$' "$T/st/costs.log")"
reply 'BROKEN: chat: send button cut off'
t "2 BROKEN -> rc 1 with the reason" 1 "^app-pages: BROKEN: chat: send button cut off"
: > "$T/reply"
t "3 no output -> rc 1" 1 "^app-pages: no reply from claude"
reply ""
t "4 empty result -> rc 1" 1 "unclear reply: (empty)"
reply 'Looks fine to me'
t "5 not OK/BROKEN -> rc 1" 1 "unclear reply: Looks fine"
printf '{"is_error":true,"subtype":"error_max_budget_usd"}' > "$T/reply"
t "6 claude error -> rc 1" 1 "no reply from claude (haiku: error_max_budget"
reply "OK"; : > "$T/noshot"
t "7 no screenshots -> rc 1, says why" 1 "no screenshots (no playwright)"
rm "$T/noshot"; unset APP_PAGES_URL || true
t "8 no URL -> the sample copy" 0 "look ok" ""
ok "8b shot got 'sample'" "$(grep -x sample "$T/shot.url")"
APP_PAGES_URL=$U t "9 URL from APP_PAGES_URL" 0 "look ok" ""
ok "9b shot got it" "$(grep -x "$U" "$T/shot.url")"
: > "$T/shotline"
t "11 shot's last line in the OK line" 0 "haiku \$0.012; shots: 7 pages, peak RAM 300 MB, 9 s)"
rm "$T/shotline"; : > "$T/skip"; rm -f "$T/claude.args"
t "12 shot exit 3 -> its line, rc 0" 0 "^skipped: no image x$"
ok "12b no claude started" "$([ -e "$T/claude.args" ] || echo y)"
rm "$T/skip"
: > "$STATE_DIR/STOP-ALL"; rm -f "$T/claude.args"
t "10 STOP-ALL -> skipped, rc 0" 0 "skipped: STOP-ALL"
ok "10b no claude started" "$([ -e "$T/claude.args" ] || echo y)"
echo "$fails failed"
[ "$fails" = 0 ]
