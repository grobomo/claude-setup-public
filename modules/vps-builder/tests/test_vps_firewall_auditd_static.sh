#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Static checks of roles vps_firewall and vps_auditd (#1199); no ansible, no root.
# The firewall must never be able to cut ssh off (decision 0019); the audit
# rules must not name a folder that may not exist (augenrules stops there).
R=$(cd "$(dirname "$0")/.." && pwd)
F=$R/roles/vps_firewall
A=$R/roles/vps_auditd
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
check "1 YAML files parse" 'for f in "$F"/*/*.yml "$A"/*/*.yml; do python3 -I -c "import sys,yaml; yaml.safe_load(open(sys.argv[1]))" "$f" || exit 1; done'
check "2 ssh is in the allowed services" 'grep -Eq "^vps_firewall_services: \[.*\bssh\b.*\]" "$F/defaults/main.yml"'
check "3 ssh is never in the remove list" '! grep -E "^vps_firewall_remove_services:" "$F/defaults/main.yml" | grep -Eq "\bssh\b"'
check "4 enable rule comes before the disable rule" '[ "$(grep -o "state.: .enabled\|state.: .disabled" "$F/tasks/main.yml" | head -1)" = "state'"'"': '"'"'enabled" ]'
check "5 rules apply to both runtime and permanent" '[ "$(grep -o "permanent.: true" "$F/tasks/main.yml" | wc -l)" -eq 2 ] && [ "$(grep -o "runtime.: true" "$F/tasks/main.yml" | wc -l)" -eq 2 ]'
check "6 home .ssh rule only when the folder exists" 'grep -q "vps_auditd_home_ssh.stat.exists" "$A/tasks/main.yml" && grep -q "when: vps_admin_user is defined" "$A/tasks/main.yml"'
check "7 audit log group defaults to wheel, not world" 'grep -qx "vps_auditd_log_group: wheel" "$A/defaults/main.yml"'
check "8 audit log folder mode has no world bits" 'grep -q "mode: \"0750\"" "$A/tasks/main.yml"'
check "9 both roles are in site.yml" 'grep -q "role: vps_firewall, tags: \[firewall\]" "$R/site.yml" && grep -q "role: vps_auditd" "$R/site.yml"'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
