#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_journald (#4555): (a) static, no ansible: the role default cap in MB
# equals SystemMaxUse in the hardening journald file (G or M, converted to MB);
# (b) play: the real role against a fake redhat.rhel_system_roles.journald that
# prints every variable it gets (stub, like #4366), plain and with --check.
# The part (b) needs ansible-playbook (ANSIBLE_PLAYBOOK overrides); it prints SKIP without.
HERE=$(cd "$(dirname "$0")/.." && pwd)
R=$HERE/roles
CONF=$HERE/../hardening/logging/10-claude-setup-persistent.conf
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
pass=0; fail=0; out=
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -25; fail=$((fail+1)); fi; }
to_mb() { # 1G -> 1024, 512M -> 512; empty on anything else
  case "$1" in
    *G) echo $(( ${1%G} * 1024 )) ;;
    *M) echo "${1%M}" ;;
  esac
}
DEF=$(sed -n 's/^vps_journald_max_disk_mb:[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' "$R/vps_journald/defaults/main.yml")
RAW=$(sed -n 's/^SystemMaxUse=\([0-9][0-9]*[GM]\)[[:space:]]*$/\1/p' "$CONF")
HMB=$(to_mb "$RAW")
check "1 role default is a number of MB ($DEF)" '[ -n "$DEF" ]'
check "2 hardening SystemMaxUse is read ($RAW -> $HMB MB)" '[ -n "$HMB" ]'
check "3 role default MB equals hardening SystemMaxUse" '[ "$DEF" = "$HMB" ]'
check "4 role tasks pass journald_persistent: true" 'grep -qE "^[[:space:]]+journald_persistent:[[:space:]]*true[[:space:]]*$" "$R/vps_journald/tasks/main.yml"'

command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook (play part)"; echo "passed $pass, failed $fail"; [ $fail -eq 0 ]; exit; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
C=$T/ac/ansible_collections/redhat/rhel_system_roles
mkdir -p "$C/roles/journald/tasks"
cat > "$C/roles/journald/tasks/main.yml" <<'EOS'
- ansible.builtin.debug: {msg: "STUB-VAR journald_persistent={{ journald_persistent | default('UNSET') | lower }}"}
- ansible.builtin.debug: {msg: "STUB-VAR journald_max_disk_size={{ journald_max_disk_size | default('UNSET') }}"}
EOS
printf 'namespace: redhat\nname: rhel_system_roles\nversion: 0.0.1\n' > "$C/galaxy.yml"
cat > play.yml <<'EOS'
- hosts: localhost
  connection: local
  become: false
  gather_facts: false
  roles: [vps_journald]
EOS
run() { out=$(ANSIBLE_ROLES_PATH=$R ANSIBLE_COLLECTIONS_PATH=$T/ac ANSIBLE_NOCOLOR=1 "$AP" -i localhost, play.yml -e ansible_user=nobody-root-test "$@" 2>&1); rc=$?; }
for mode in plain --check; do
  if [ "$mode" = plain ]; then run; else run --check; fi
  check "$mode: play exits 0, failed=0" '[ $rc -eq 0 ] && echo "$out" | grep -qE "failed=0"'
  check "$mode: journald_persistent passed on is true" 'echo "$out" | grep -q "STUB-VAR journald_persistent=true"'
  check "$mode: disk cap passed on equals the role default ($DEF)" 'echo "$out" | grep -q "STUB-VAR journald_max_disk_size=$DEF\""'
done
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
