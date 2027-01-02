#!/bin/sh
# End-to-end test of log forwarding (#68, wiki/plans/log-forwarding.md):
# roles vps_log_receiver + vps_log_sender in systemd containers.
# Runs on a THROWAWAY CI runner with docker (never on a real server):
# starts privileged containers. Hosts (container names = DNS names):
#   log1  receiver
#   web1  sender, cert from the fleet log CA  -> must arrive
#   bad1  sender, cert from ANOTHER CA        -> refused
#   evil1 sender, right CA, name not permitted -> refused
# shellcheck disable=SC2016,SC2034
command -v docker >/dev/null || { echo "needs docker"; exit 2; }
[ -n "$CI" ] || { echo "CI only (starts privileged containers)"; exit 2; }
SRC=$(cd "$(dirname "$0")/.." && pwd)
IMG=quay.io/almalinuxorg/10-init@sha256:23e971919940bec58a6bd560691f1368ce103ecfb4776386acd5af0c3ad2a549
D=example.org; NET=logtest
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# MUT=anon: mutation check. The receiver accepts any client, so
# checks 8-9 MUST fail (CI asserts that).
if [ "${MUT:-}" = anon ]; then
  cp -r "$SRC" "$T/src"; SRC=$T/src
  sed -i 's#pki_authmode: x509/name#pki_authmode: anon#' "$SRC/roles/vps_log_receiver/tasks/main.yml"
fi
# MUT=boxlocal: mutation check. The box ruleset also writes the
# local files, so check 15 (no local copy) MUST fail (#5427).
if [ "${MUT:-}" = boxlocal ]; then
  cp -r "$SRC" "$T/src"; SRC=$T/src
  sed -i 's#^    call to_log_host#&\n    call local_files#' "$SRC/roles/vps_log_sender/templates/console-box-socket.conf.j2"
fi
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -20; diag; fail=$((fail+1)); fi; }
# diag: why rsyslog is unhappy (CI-only failures need evidence in the log)
diag() {
  [ -n "${DIAG_DONE:-}" ] && return; DIAG_DONE=1
  for h in log1 web1 bad1 evil1; do
    echo "--- diag $h"
    x "$h" systemctl status rsyslog --no-pager -l 2>&1 | tail -15
    x "$h" journalctl -u rsyslog --no-pager -n 30 2>&1
    x "$h" rsyslogd -N1 2>&1 | tail -5
    # unit has StandardOutput=null, so stderr is lost: run in foreground
    x "$h" sh -c 'timeout 5 rsyslogd -n -iNONE 2>&1 | tail -20'
  done
  echo "--- diag host: AppArmor denials"
  { dmesg 2>/dev/null || sudo -n dmesg 2>/dev/null; } | grep 'apparmor="DENIED"' | tail -10
}
mkca() { openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$T/$1.key" -out "$T/$1.crt" -days 30 -subj "/CN=$1" 2>/dev/null; }
mkca ca; mkca other
chmod 644 "$T"/*

docker network create "$NET" >/dev/null
start() {
  docker run -d --name "$1" --hostname "$1.$D" --network "$NET" \
    --network-alias "$1.$D" --privileged --cgroupns=host \
    -v /sys/fs/cgroup:/sys/fs/cgroup:rw -v "$SRC:/src:ro" -v "$T:/ca:ro" \
    "$IMG" /usr/sbin/init >/dev/null
}
x() { docker exec "$@"; }
for h in log1 web1 bad1 evil1; do start "$h"; done
for h in log1 web1 bad1 evil1; do
  x "$h" dnf -y -q install ansible-core rhel-system-roles openssl nmap-ncat >/dev/null 2>&1 &
done
wait
# A parallel install can fail quietly (mirror hiccup, CI run
# 48694001588): retry once in the open, then insist.
for h in log1 web1 bad1 evil1; do
  x "$h" sh -c 'command -v ansible-playbook' >/dev/null 2>&1 && continue
  echo "retry install on $h"
  x "$h" dnf -y -q install ansible-core rhel-system-roles openssl nmap-ncat
  x "$h" sh -c 'command -v ansible-playbook' >/dev/null || { echo "no ansible on $h"; exit 1; }
done

# play NAME ROLE CA [extra -e args]: apply a role on host NAME
play() {
  h=$1; role=$2; ca=$3; shift 3
  x "$h" sh -c "printf '%s\n' '- hosts: localhost' '  connection: local' '  gather_facts: true' '  roles: [$role]' > /p.yml"
  out=$(x -e ANSIBLE_ROLES_PATH=/src/roles -e ANSIBLE_NOCOLOR=1 "$h" \
    ansible-playbook -i localhost, /p.yml -e vps_log_name="$h.$D" \
    -e "vps_log_ca_cert_src=/ca/$ca.crt" -e "vps_log_ca_key_src=/ca/$ca.key" "$@" 2>&1)
  rc=$?
}
send() { h=$1 c=$2; shift 2; play "$h" vps_log_sender "$c" "$@" -e "vps_log_server=log1.$D" -e "vps_log_server_name=log1.$D"; }
# got TEXT [SECONDS]: TEXT shows up on the receiver under /var/log/remote
got() { i=0; while [ $i -lt "${2:-30}" ]; do x log1 grep -rqs "$1" /var/log/remote && return 0; sleep 1; i=$((i+1)); done; return 1; }

# Dry runs (--check) on fresh hosts first: the #68 fleet dry
# run failed on a key that --check never made (CI 48817853671).
play log1 vps_log_receiver ca --check -e vps_log_manage_firewall=false \
  -e '{"vps_log_permitted_clients":["web1.example.org"]}'
check "0a receiver dry run, fresh host" '[ $rc -eq 0 ]'
send web1 ca --check
check "0b sender dry run, fresh host" '[ $rc -eq 0 ]'
check "0c dry runs wrote no key" '! x log1 test -e /etc/pki/tls/private/fleet-log.key && ! x web1 test -e /etc/pki/tls/private/fleet-log.key'
play log1 vps_log_receiver ca -e vps_log_manage_firewall=false \
  -e '{"vps_log_permitted_clients":["web1.example.org","bad1.example.org"]}'
check "1 receiver role applies" '[ $rc -eq 0 ]'
play log1 vps_log_receiver ca -e vps_log_manage_firewall=false \
  -e '{"vps_log_permitted_clients":["web1.example.org","bad1.example.org"]}'
check "2 receiver rerun: no changes" '[ $rc -eq 0 ] && echo "$out" | grep -q "changed=0 "'
send web1 ca;  check "3 sender role applies" '[ $rc -eq 0 ]'
send web1 ca;  check "4 sender rerun: no changes" '[ $rc -eq 0 ] && echo "$out" | grep -q "changed=0 "'
send bad1 other; check "5 sender with other CA applies" '[ $rc -eq 0 ]'
# bad1 must TRUST the fleet CA (so it accepts log1) but present a
# cert from the other CA: then only the receiver can refuse it.
# Without this, check 8 passed even with MUT=anon (CI 48694001588).
caf=$(x bad1 sh -c "grep -rhoE 'CAFile=\"[^\"]+\"' /etc/rsyslog.conf /etc/rsyslog.d | head -1 | cut -d'\"' -f2")
[ -n "$caf" ] && x bad1 cp /ca/ca.crt "$caf" && x bad1 systemctl restart rsyslog
# sha256sum, not cmp: the image has no diffutils (CI 48696467181)
hsum() { x bad1 sha256sum "$1" | cut -d' ' -f1; }
check "5b bad1 trusts the fleet CA, own cert from other CA" '[ -n "$caf" ] && [ "$(hsum /ca/ca.crt)" = "$(hsum "$caf")" ]'
send evil1 ca;   check "6 sender with unlisted name applies" '[ $rc -eq 0 ]'

x web1 logger "E2E-OK-web1"
check "7 happy: web1 line arrives" 'got E2E-OK-web1'
x bad1 logger "E2E-BAD-otherca"
check "8 cert from other CA: refused" '! got E2E-BAD-otherca 15'
x evil1 logger "E2E-BAD-name"
check "9 name not permitted: refused" '! got E2E-BAD-name 15'
x web1 sh -c 'echo "<13>E2E-BAD-plain" | nc -w 3 log1.example.org 6514' 2>/dev/null
check "10 plain TCP (no TLS): refused" '! got E2E-BAD-plain 10'

# Box-only socket (#5427): root and a non-root user send through it;
# both lines reach log1, and web1 keeps no copy (journal, syslog file).
BOX=/run/console-runner/log.sock
check "12 box socket exists, any user may write" '[ "$(x web1 stat -c %a "$BOX")" = 666 ]'
x web1 logger -u "$BOX" "E2E-BOX-root"
x web1 runuser -u nobody -- logger -u "$BOX" "E2E-BOX-user"
check "13 box line from root arrives" 'got E2E-BOX-root'
check "14 box line from non-root user arrives" 'got E2E-BOX-user'
# control: a normal line IS in /var/log/messages, so the grep below can see
i=0; while [ $i -lt 20 ] && ! x web1 grep -qs E2E-OK-web1 /var/log/messages; do sleep 1; i=$((i+1)); done
check "15a control: normal line is in /var/log/messages" 'x web1 grep -qs E2E-OK-web1 /var/log/messages'
sleep 3
check "15 box lines are in neither journal nor /var/log/messages on web1" \
  '! x web1 sh -c "journalctl -a --no-pager | grep -q E2E-BOX || grep -qs E2E-BOX /var/log/messages"'

x log1 systemctl stop rsyslog
x web1 logger "E2E-QUEUED"
sleep 5
x log1 systemctl start rsyslog
check "11 outage: queued line arrives later" 'got E2E-QUEUED 90'

for h in log1 web1 bad1 evil1; do docker rm -f "$h" >/dev/null; done
docker network rm "$NET" >/dev/null
echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
