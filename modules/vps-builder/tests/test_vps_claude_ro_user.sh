#!/bin/sh
# Tests role vps_claude_ro_user (#68 step a). Run as root in a
# THROWAWAY container (CI: almalinux:10, debian:12): it creates
# accounts and edits /etc/sudoers.d. Needs ansible-core.
# shellcheck disable=SC2016,SC2034
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
ROLES=$(cd "$(dirname "$0")/.." && pwd)/roles
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
# Log groups exist on real servers (systemd); not in slim images.
for g in systemd-journal adm; do getent group $g >/dev/null || groupadd -r $g; done
getent group wheel >/dev/null || groupadd -r wheel
KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITESTKEYONLYxxxxxxxxxxxxxxxxxxxxxxxxxxxxx test"
echo "$KEY" > key.pub; : > empty.pub; echo "not a key" > bad.pub
cat > play.yml <<'EOF'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_claude_ro_user]
EOF
# run EXTRA-VARS...: plays the role on this container
run() { out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_deploy_from=203.0.113.5 "$@" 2>&1); rc=$?; }
U=claude-ro; AK=/home/$U/.ssh/authorized_keys

run
check "1 no key set (default): role skips, no account" '[ $rc -eq 0 ] && ! id $U >/dev/null 2>&1'
run -e vps_claude_ro_pubkey_file="$T/empty.pub"
check "1b empty key file: refused, no account" '[ $rc -ne 0 ] && echo "$out" | grep -q "is not a public key" && ! id $U >/dev/null 2>&1'

run -e vps_claude_ro_pubkey_file="$T/key.pub"
check "2 key: exit 0, account made" '[ $rc -eq 0 ] && id $U >/dev/null'
check "3 groups: own + adm + systemd-journal only" '[ "$(id -nG $U | tr " " "\n" | sort | tr "\n" " ")" = "adm claude-ro systemd-journal " ]'
check "4 password locked" 'passwd -S $U | grep -qE "^$U (L|LK) "'
check "5 .ssh 700, keys 600, owned" '[ "$(stat -c %a:%U /home/$U/.ssh)" = 700:$U ] && [ "$(stat -c %a:%U $AK)" = 600:$U ]'
check "6 key line: restrict, from= builder" 'grep -qxF "restrict,from=\"203.0.113.5\" $KEY" $AK && [ "$(wc -l < $AK)" = 1 ]'

run -e vps_claude_ro_pubkey_file="$T/key.pub"
check "7 second run: nothing changed" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'

# Drift: someone adds wheel, a sudoers file, a second key.
usermod -aG wheel $U; mkdir -p /etc/sudoers.d
echo "$U ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/90-$U
echo "ssh-rsa AAAAextra intruder" >> $AK
run -e vps_claude_ro_pubkey_file="$T/key.pub"
check "8 drift fixed: wheel gone" '[ $rc -eq 0 ] && ! id -nG $U | grep -qw wheel'
check "9 drift fixed: sudoers file gone" '[ ! -e /etc/sudoers.d/90-$U ]'
check "10 drift fixed: extra key gone" '! grep -q intruder $AK'

run -e vps_claude_ro_pubkey_file="$T/key.pub" -e vps_claude_ro_user=root
check "11 name root: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "claude-ro: bad name"'
run -e vps_claude_ro_pubkey_file="$T/key.pub" -e '{"vps_claude_ro_groups":["adm","wheel"]}'
check "12 wheel in groups: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "claude-ro: bad name"'
run -e vps_claude_ro_pubkey_file="$T/key.pub" -e vps_deploy_from=
check "13 no from= address: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "vps_deploy_from unset"'
run -e vps_claude_ro_pubkey_file="$T/bad.pub"
check "14 key file not a key: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "is not a public key"'

rm -rf "$T"
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
