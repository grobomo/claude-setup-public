#!/bin/bash
# Plays roles/vps_updates/tasks/reboot.yml locally with a stub (#4253).
R=$(cd "$(dirname "$0")/.." && pwd)
command -v ansible-playbook >/dev/null || { echo "SKIP no ansible-playbook"; exit 0; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/roles"; ln -s "$R/roles/vps_updates" "$W/roles/vps_updates"
printf 'localhost ansible_connection=local\n' > "$W/inv"
cat > "$W/play.yml" <<'Y'
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.include_role:
        name: vps_updates
        tasks_from: reboot.yml
Y
stub() { # HELP_RC R_RC
  printf '#!/bin/sh\n[ "$1" = --help ] && exit %s\nexit %s\n' "$1" "$2" > "$W/stub"
  chmod +x "$W/stub"
}
run() { (cd "$W" && ANSIBLE_ROLES_PATH="$W/roles" ANSIBLE_NOCOLOR=1 \
  ansible-playbook -i inv play.yml -e vps_updates_restart_cmd="$W/stub" 2>&1); }
pass=0; fail=0
ck() { if [ "$2" = ok ]; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
stub 1 1; o=$(run)
{ echo "$o" | grep -q "reboot check skipped: needs-restarting is not installed yet" &&
  ! echo "$o" | grep -q "reboot by hand: a reboot" && echo "$o" | grep -q "failed=0"; } && ck "1 no --help: skipped line" ok || ck "1 no --help: skipped line" no
stub 0 1; o=$(run)
{ [ "$(echo "$o" | grep -c "reboot by hand: a reboot")" = 1 ] &&
  ! echo "$o" | grep -q "check skipped" && echo "$o" | grep -q "failed=0"; } && ck "2 rc 1: by-hand line once" ok || ck "2 rc 1: by-hand line once" no
stub 0 0; o=$(run)
{ ! echo "$o" | grep -q "reboot by hand: a reboot" && ! echo "$o" | grep -q "check skipped" &&
  echo "$o" | grep -q "failed=0"; } && ck "3 rc 0: neither" ok || ck "3 rc 0: neither" no
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
