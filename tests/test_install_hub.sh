#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2317  # eval strings, call via ok
# Test modules/hub/install-hub.sh (#1983) in a ROOT prefix with a fake
# systemctl: accounts, token files and modes, symlink refusal, the
# unit verifies, and the hub started the way the unit starts it
# passes the contract tests over a 0660 socket in a 0750 folder.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/modules/hub/install-hub.sh
T=$(mktemp -d); trap 'kill "${HP:-}" 2>/dev/null; rm -rf "$T"' EXIT
U=$(id -un)
printf '#!/bin/sh\necho "$*" >> %s/sc.log\n' "$T" > "$T/sc"; chmod +x "$T/sc"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/r; E=$R/etc/claude-hub; mkdir -p "$R"
run() { ROOT=$R SYSTEMCTL=$T/sc sh "$I" "$@"; }
out=$(run "$U" 2>&1); rc=$?
ok "run exits 0 ($out)" '[ $rc = 0 ]'
ok "no token in output" '! printf "%s" "$out" | grep -Eq "[0-9a-f]{64}"'
ok "unit 0644" '[ "$(stat -c %a "$R/etc/systemd/system/claude-hub.service")" = 644 ]'
ok "system user made" 'grep -q "^useradd --system --user-group .* claude-hub$" "$R/accounts.log"'
ok "account joins group" 'grep -qx "usermod -aG claude-hub $U" "$R/accounts.log"'
ok "own token owned by account" 'grep -qx "chown $U: $E/tokens.d/$U" "$R/accounts.log"'
ok "map owned by claude-hub" 'grep -qx "chown claude-hub:claude-hub $E/tokens.json.tmp" "$R/accounts.log"'
ok "token file 0400" '[ "$(stat -c %a "$E/tokens.d/$U")" = 400 ]'
ok "map 0400" '[ "$(stat -c %a "$E/tokens.json")" = 400 ]'
ok "folders 0755" '[ "$(stat -c %a "$E")$(stat -c %a "$E/tokens.d")" = 755755 ]'
tok=$(cat "$E/tokens.d/$U")
ok "map: token -> account, manager" 'python3 -I -c "import json,sys; m=json.load(open(sys.argv[1])); assert m[sys.argv[2]]=={\"agent\":sys.argv[3],\"role\":\"manager\"}" "$E/tokens.json" "$tok" "$U"'
ok "enabled and restarted" 'grep -qx "enable claude-hub.service" "$T/sc.log" && grep -qx "restart claude-hub.service" "$T/sc.log"'
run "$U" >/dev/null 2>&1
ok "re-run keeps the token" '[ "$(cat "$E/tokens.d/$U")" = "$tok" ]'
# Service tokens (#2212): clock and pain-responder, kept on re-run.
SE=$E/service-env
svt() { sed -n "s/^$2=//p" "$SE/$1.env"; }
ct=$(svt clock HUB_TOKEN); pt=$(svt pain-responder HUB_AGENT_TOKEN)
ok "service env files 0600, folder 0700" '[ "$(stat -c %a "$SE/clock.env")$(stat -c %a "$SE/pain-responder.env")$(stat -c %a "$SE")" = 600600700 ]'
ok "service tokens are 64 hex and differ" '[ ${#ct} = 64 ] && [ ${#pt} = 64 ] && [ "$ct" != "$pt" ] && [ -z "${ct//[0-9a-f]/}" ]'
ok "map has both service agents as worker" 'python3 -I -c "import json,sys; m=json.load(open(sys.argv[1])); assert m[sys.argv[2]]=={\"agent\":\"clock\",\"role\":\"worker\"}; assert m[sys.argv[3]]=={\"agent\":\"pain-responder\",\"role\":\"worker\"}" "$E/tokens.json" "$ct" "$pt"'
ok "drop-ins point at the env files" 'grep -qx "EnvironmentFile=/etc/claude-hub/service-env/clock.env" "$R/etc/systemd/system/clock.service.d/10-hub-token.conf" && grep -qx "EnvironmentFile=/etc/claude-hub/service-env/pain-responder.env" "$R/etc/systemd/system/pain-responder.service.d/10-hub-token.conf"'
ok "no service token in output" '! printf "%s" "$out" | grep -qF -e "$ct" -e "$pt"'
run "$U" >/dev/null 2>&1
ok "re-run keeps service tokens" '[ "$(svt clock HUB_TOKEN)" = "$ct" ] && [ "$(svt pain-responder HUB_AGENT_TOKEN)" = "$pt" ]'
ok "re-run keeps them in the map" 'grep -qF "$ct" "$E/tokens.json" && grep -qF "$pt" "$E/tokens.json"'
ok "responder try-restarted" 'grep -qx "try-restart pain-responder.service" "$T/sc.log"'
ok "no clock start without its unit" '! grep -qx "start clock.service" "$T/sc.log"'
mkdir -p "$R/etc/systemd/system"; : > "$R/etc/systemd/system/clock.service"
run "$U" >/dev/null 2>&1
ok "clock started when its unit exists" 'grep -qx "start clock.service" "$T/sc.log"'
ok "bad user refused" '! run "a;b" >/dev/null 2>&1'
ok "claude-hub as account refused" '! run claude-hub >/dev/null 2>&1'
ok "no user: usage" '! sh "$I" >/dev/null 2>&1'
ok "not root, no ROOT: refused" '! SYSTEMCTL=$T/sc sh "$I" "$U" >/dev/null 2>&1'
# Symlinked token file (#1737): refused, target untouched.
V=$T/victim; echo keep > "$V"; chmod 0644 "$V"
rm -f "$E/tokens.d/$U"; ln -s "$V" "$E/tokens.d/$U"
ok "symlinked token file refused" '! run "$U" >/dev/null 2>&1'
ok "symlink target untouched" '[ "$(stat -c %a "$V")$(cat "$V")" = 644keep ]'
rm -f "$E/tokens.d/$U" "$E/tokens.json"; ln -s "$T/v2" "$E/tokens.json"
ok "symlinked map refused" '! run "$U" >/dev/null 2>&1 && [ ! -e "$T/v2" ]'
rm -f "$E/tokens.json"
# Unit verifies: no line about our unit
# (verify also warns on unrelated host
# units, e.g. on the CI runner).
if command -v systemd-analyze >/dev/null; then
  v=$(systemd-analyze verify "$D/modules/hub/claude-hub.service" 2>&1 | grep 'claude-hub')
  ok "systemd-analyze verify clean ($v)" '[ -z "$v" ]'
else
  echo "skip: no systemd-analyze"
fi
# Start the hub with the unit's ExecStart: %t, %S, %E mapped into T,
# the runtime folder made 0750 as RuntimeDirectoryMode does.
mkdir -p "$T/run/claude-hub" "$T/state/claude-hub"; chmod 0750 "$T/run/claude-hub"
run "$U" >/dev/null 2>&1; cp "$E/tokens.d/$U" "$T/mytoken"
line=$(sed -n 's/^ExecStart=//p' "$D/modules/hub/claude-hub.service")
line=${line//\/opt\/claude-setup/$D}
line=${line//%t/$T/run}; line=${line//%S/$T/state}; line=${line//%E/$R/etc}
read -ra cmd <<< "$line"
SOCK=$T/run/claude-hub/hub.sock
start() { rm -f "$SOCK"; "$@" & HP=$!; for _ in $(seq 50); do [ -S "$SOCK" ] && return; sleep 0.1; done; }
call() {  # call TOKEN PATH -> HTTP status
  python3 -I - "$SOCK" "$1" "$2" <<'PY'
import socket, sys
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1])
s.sendall(("GET %s HTTP/1.0\r\nX-Agent-Token: %s\r\n\r\n" % (sys.argv[3], sys.argv[2])).encode())
d = b""
while True:
    c = s.recv(4096)
    if not c: break
    d += c
print(d.split()[1].decode())
PY
}
start "${cmd[@]}"
ok "socket 0660" '[ "$(stat -c %a "$SOCK")" = 660 ]'
ok "socket group is the hub's group" '[ "$(stat -c %G "$SOCK")" = "$(id -gn)" ]'
ok "own token accepted" '[ "$(call "$(cat "$T/mytoken")" /tasks)" = 200 ]'
ok "unknown token 401" '[ "$(call bad /tasks)" = 401 ]'
kill "$HP"; wait "$HP" 2>/dev/null
# Contract tests: same argv, --test-mode instead of --tokens (the
# tests make up their own agent tokens).
tm=(); skip=0
for a in "${cmd[@]}"; do
  if [ $skip = 1 ]; then skip=0; continue; fi
  if [ "$a" = --tokens ]; then skip=1; continue; fi
  tm+=("$a")
done
rm -f "$T/state/claude-hub/hub.db"
start "${tm[@]}" --test-mode
c=$(cd "$D" && python3 -I tests/hub/test_contract.py --target "$SOCK" 2>&1); rc=$?
ok "contract tests on unit-style hub (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$c" | tail -5
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
