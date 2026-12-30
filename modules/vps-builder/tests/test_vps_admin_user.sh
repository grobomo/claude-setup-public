#!/bin/sh
# Tests role vps_admin_user (#1199): refuses a bad name or an empty
# key file, makes a locked account in the admin group with its keys,
# and a second run changes nothing. Run as root in a THROWAWAY
# container (CI: almalinux:10): it creates an account. Needs ansible-core.
# shellcheck disable=SC2016,SC2034
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
ROLES=$(cd "$(dirname "$0")/.." && pwd)/roles
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
K1="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPHONEKEYxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx phone"
K2="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBACKUPKEYxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx backup"
printf '%s\n%s\n' "$K1" "$K2" > keys.pub
: > empty.pub
cat > play.yml <<'P'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_admin_user]
P
run() { out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_admin_group=wheel -e vps_admin_keys_file="$T/keys.pub" "$@" 2>&1); rc=$?; }
AK=/home/boss/.ssh/authorized_keys
getent group wheel >/dev/null || groupadd wheel

run
check "1 no name: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_admin_user"'
run -e vps_admin_user=root
check "2 name root: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_admin_user"'
run -e vps_admin_user=deploy
check "3 name deploy: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_admin_user"'
run -e 'vps_admin_user=Bad;name'
check "4 bad characters: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_admin_user"'
run -e vps_admin_user=boss -e vps_admin_keys_file="$T/empty.pub"
check "5 empty key file: refused, no account" '[ $rc -ne 0 ] && echo "$out" | grep -q "holds no public keys" && ! id boss >/dev/null 2>&1'
run -e vps_admin_user=boss
check "6 good run: account, wheel, both keys" '[ $rc -eq 0 ] && id -nG boss | grep -qw wheel && [ "$(wc -l < $AK)" = 2 ] && grep -qxF "$K1" $AK && grep -qxF "$K2" $AK'
check "7 modes: .ssh 0700, keys 0600, owner boss" '[ "$(stat -c %a /home/boss/.ssh)" = 700 ] && [ "$(stat -c %a:%U $AK)" = 600:boss ]'
check "8 password locked" 'passwd -S boss | grep -qE "^boss (L|LK)"'
run -e vps_admin_user=boss
check "9 second run: nothing changed" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'
usermod -p '$6$salt$hashhashhash' boss
run -e vps_admin_user=boss
check "10 a password the person set is kept" '[ $rc -eq 0 ] && grep -q "^boss:\$6\$salt" /etc/shadow'
echo "evil" >> $AK
run -e vps_admin_user=boss
check "11 key file drift is put back" '[ $rc -eq 0 ] && ! grep -q evil $AK && [ "$(wc -l < $AK)" = 2 ]'

rm -rf "$T"
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
