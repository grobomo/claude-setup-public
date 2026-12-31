#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034,SC2120
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_timezone (#4336): the part 5 inventory copy (empty vps_timezone)
# keeps the zone; without the host var group_vars/all.yml sets America/Chicago.
# Needs ansible-playbook (ANSIBLE_PLAYBOOK overrides); skips without it.
M=$(cd "$(dirname "$0")/.." && pwd)
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -25; fail=$((fail+1)); fi; }
mkdir bin proj
cat > bin/timedatectl <<'EOS'
#!/bin/sh
# fake: zone is Europe/Paris; set-timezone calls are logged
case "$1" in
  show) echo Europe/Paris ;;
  set-timezone) echo "set-timezone $2" >> "$CALLS" ;;
esac
EOS
chmod +x bin/timedatectl
cp -r "$M/group_vars" proj/group_vars
cat > proj/play.yml <<'EOS'
- hosts: localhost
  connection: local
  become: false
  gather_facts: false
  roles: [vps_timezone]
EOS
# run INVENTORY: plays the role against that inventory file
run() { : > "$T/calls"; out=$(cd proj && CALLS="$T/calls" PATH="$T/bin:$PATH" ANSIBLE_ROLES_PATH="$M/roles" ANSIBLE_NOCOLOR=1 \
    "$AP" -i "$1" play.yml 2>&1); rc=$?; }
# 1: the part 5 copy, with its own USER words filled in
sed 's/USER/nobody/' "$M/inventory.local.example.yml" > proj/part5.yml
run part5.yml
check "1 part 5 inventory copy: no set-timezone call" '[ $rc -eq 0 ] && [ ! -s "$T/calls" ]'
# 2: the same without the host var
grep -v vps_timezone proj/part5.yml > proj/plain.yml
run plain.yml
check "2 no host var: one set-timezone America/Chicago" '[ $rc -eq 0 ] && [ "$(cat "$T/calls")" = "set-timezone America/Chicago" ]'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
