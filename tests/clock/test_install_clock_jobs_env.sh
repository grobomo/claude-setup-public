#!/bin/bash
# Tests modules/clock/install-clock-jobs-env.sh in its non-root test
# mode (#2842): good file copied 0600, every bad input refuses and
# shellcheck disable=SC2015,SC2016  # ok/no never fail; literal $ and backtick are the input
# writes nothing, no value in the output.
set -u
cd "$(dirname "$0")/../.." || exit 1
S=$PWD/modules/clock/install-clock-jobs-env.sh
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
pass=0; failn=0
ok() { pass=$((pass+1)); echo "ok - $1"; }
no() { failn=$((failn+1)); echo "FAIL - $1"; }
V=$W/values; T=$W/etc/clock/jobs.env
run() { out=$(env CLOCK_ENV_TEST=1 CLOCK_ENV_VALUES="$V" \
  CLOCK_ENV_TARGET="$T" sh "$S" "$@" 2>&1); rc=$?; }
good() { mkdir -p "$W/etc"
  printf '%s\n' '# values' 'HUB_DB=/srv/hubv/hub.db' \
    'VPS_HOST=vpsq.example.org' 'SHIP_SSH_KEY=/srv/keyv/id_x' \
    'THIRD_WATCHER_URL_FILE=/srv/twv/url' \
    'PUSH_SUBS_FILE=/srv/psv/subs.json' > "$V"; chmod 600 "$V"; }

run; [ $rc -ne 0 ] || no "missing file refuses"
good; run
if [ $rc -eq 0 ] && cmp -s "$V" "$T" && \
   [ "$(stat -c %a "$T")" = 600 ]; then ok "good file -> 0600 copy"
else no "good file: rc $rc $out"; fi
h=$(sha256sum < "$V" | cut -d' ' -f1)
case $out in *"sha256: $h"*) ok "prints source sha256" ;;
  *) no "sha256 line" ;; esac
case $out in *hubv*|*vpsq*|*keyv*|*twv*|*psv*) no "value leaked" ;;
  *) ok "no value in output" ;; esac
run extra; [ $rc -ne 0 ] && ok "argument refuses" || no "argument"
env -u CLOCK_ENV_TEST CLOCK_ENV_VALUES="$V" CLOCK_ENV_TARGET="$T" \
  sh "$S" >/dev/null 2>&1 && no "no test flag" || ok "non-root needs flag"

bad() {  # $1 name, $2 extra line
  rm -rf "${W:?}/etc"; good
  [ -z "${3:-}" ] || sed -i "/^VPS_HOST=/d" "$V"
  printf "%s\n" "$2" >> "$V"; run
  if [ $rc -ne 0 ] && [ ! -e "$T" ] && [ ! -e "$W/etc/clock" ]; then
    case $out in *leakv*) no "$1: leaked" ;; *) ok "$1 refuses" ;; esac
  else no "$1: rc $rc"; fi; }
bad "unknown key" 'FOO=/leakv'
bad "CMD key" 'DEADMAN_SUBS_SEND_CMD=/bin/leakv'
bad "space" 'VPS_HOST=a leakv'
bad "dollar" 'HUB_DB=/x/$leakv'
bad "backtick" 'HUB_DB=/x/`leakv`'
bad "relative path" 'HUB_DB=leakv/hub.db'
bad "slash in host" 'VPS_HOST=leakv/x'
bad "dash-first host" 'VPS_HOST=-Fxleakv' nohost
bad "quote" "SHIP_SSH_KEY='/leakv'"
bad "no equals" 'leakv'
sed -i '/^HUB_DB/d' "$V"
bad "duplicate key" 'VPS_HOST=leakv'

rm -rf "${W:?}/etc"; good; chmod 644 "$V"; run
[ $rc -ne 0 ] && [ ! -e "$T" ] && ok "mode 0644 refuses" || no "mode"
rm -rf "${W:?}/etc"; good; mv "$V" "$W/real"; ln -s "$W/real" "$V"; run
[ $rc -ne 0 ] && [ ! -e "$T" ] && ok "symlink source refuses" || no "src link"
rm -f "$V"; good; mkdir -p "$W/etc/clock"; echo x > "$W/other"
ln -s "$W/other" "$T"; run
[ $rc -ne 0 ] && [ "$(cat "$W/other")" = x ] && ok "symlink target refuses" \
  || no "target link"

# SHIP_HOST_KEY (#2949): fake key, documentation IP
KEY='ssh-ed25519 AAAAFAKEKEYfakekey0123456789'
withkey() { rm -rf "${W:?}/etc"; good
  printf '%s\n' "SHIP_HOST_KEY=$1" >> "$V"; sed -i 's/^VPS_HOST=.*/VPS_HOST=203.0.113.5/' "$V"; }
withkey "$KEY"; run
KH=$W/etc/clock/ship_known_hosts
if [ $rc -eq 0 ] && [ "$(stat -c %a "$KH")" = 644 ] && \
   [ "$(cat "$KH")" = "203.0.113.5 $KEY" ]; then ok "known_hosts 0644 host+key"
else no "known_hosts: rc $rc $out"; fi
grep -qx "SHIP_KNOWN_HOSTS=$KH" "$T" && ! grep -q SHIP_HOST_KEY "$T" \
  && [ "$(stat -c %a "$T")" = 600 ] && ok "jobs.env points at known_hosts" \
  || no "jobs.env pointer"
case $out in *AAAAFAKE*|*203.0.113*) no "key/host leaked" ;;
  *) ok "no key or host in output" ;; esac
withkey "ssh-ed25519 AAAA leakv"; run
[ $rc -ne 0 ] && [ ! -e "$T" ] && ok "bad key refuses" || no "bad key"
withkey "$KEY"; sed -i '/^VPS_HOST=/d' "$V"; run
[ $rc -ne 0 ] && [ ! -e "$T" ] && ok "key without host refuses" || no "no host"
withkey "$KEY"; mkdir -p "$W/etc/clock"; echo x > "$W/other"
ln -s "$W/other" "$W/etc/clock/ship_known_hosts"; run
[ $rc -ne 0 ] && [ "$(cat "$W/other")" = x ] && [ ! -e "$T" ] \
  && ok "symlink known_hosts refuses" || no "kh link"
echo "$pass passed, $failn failed"
[ $failn -eq 0 ]
