#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034,SC2120
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_ssh_root_off (#4266): --check must not stop the rollback timer
# (it does not exist in a dry run). Needs ansible-playbook (ANSIBLE_PLAYBOOK
# overrides); skips without it. A fake systemctl knows only sshd.
R=$(cd "$(dirname "$0")/.." && pwd)/roles
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -25; fail=$((fail+1)); fi; }
mkdir bin
cat > bin/systemctl <<'EOS'
#!/bin/sh
# fake: sshd is loaded and active, every other unit is not found
case "$*" in
  *sshd*) printf 'LoadState=loaded\nActiveState=active\nSubState=running\nUnitFileState=enabled\nFragmentPath=/usr/lib/systemd/system/sshd.service\nDescription=sshd\nId=sshd.service\nNames=sshd.service\n' ;;
  *) printf 'LoadState=not-found\nActiveState=inactive\nSubState=dead\n' ;;
esac
exit 0
EOS
chmod +x bin/systemctl
cat > play.yml <<'EOS'
- hosts: localhost
  connection: local
  become: false
  gather_facts: false
  roles: [vps_ssh_root_off]
EOS
# run: plays the role in --check mode against $T/rootoff.conf
run() { out=$(PATH="$T/bin:$PATH" ANSIBLE_ROLES_PATH=$R ANSIBLE_NOCOLOR=1 "$AP" -i localhost, play.yml --check \
    -e vps_ssh_root_off_file="$T/rootoff.conf" -e ansible_user=nobody-root-test "$@" 2>&1); rc=$?; }
rm -f rootoff.conf
run
check "1 --check, no drop-in: exits 0, failed=0, no file written" '[ $rc -eq 0 ] && echo "$out" | grep -qE "failed=0" && [ ! -e rootoff.conf ]'
printf 'PermitRootLogin no\n' > rootoff.conf
run
check "2 --check, drop-in in place: changed=0, failed=0" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'
# 3 (#4496): connected as root -> refused, names ansible_user and vps_deploy_user, no drop-in
rm -f rootoff.conf
run -e ansible_user=root
check "3 connected as root: failed=1, message names ansible_user and vps_deploy_user, no file" '[ $rc -ne 0 ] && echo "$out" | grep -qE "failed=1" && echo "$out" | grep -q "ansible_user" && echo "$out" | grep -q "vps_deploy_user" && [ ! -e rootoff.conf ]'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
