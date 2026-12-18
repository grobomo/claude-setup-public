#!/bin/sh
# Static checks of role vps_monitoring (#1254); no ansible, no root: runs
# anywhere (the container test test_vps_monitoring.sh applies the role).
# shellcheck disable=SC2016,SC2034
R=$(cd "$(dirname "$0")/.." && pwd)
M=$R/roles/vps_monitoring
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
check "1 YAML files parse" 'for f in "$M"/*/*.yml "$R/site.yml"; do python3 -I -c "import sys,yaml; yaml.safe_load(open(sys.argv[1]))" "$f" || exit 1; done'
check "2 role is in site.yml with tag monitoring" 'grep -q "role: vps_monitoring, tags: \[monitoring\]" "$R/site.yml"'
check "3 deployed sources exist" '[ -f "$R/../monitoring/heartbeat/send-heartbeat.sh" ] && [ -f "$R/../monitoring/heartbeat/send-heartbeat.timer" ]'
check "4 tasks name those same sources" 'grep -q "monitoring/heartbeat/send-heartbeat.sh" "$M/tasks/heartbeat.yml" && grep -q "monitoring/heartbeat/send-heartbeat.timer" "$M/tasks/heartbeat.yml"'
check "5 unit runs as the named user, never root" 'grep -qx "User={{ vps_heartbeat_user }}" "$M/templates/send-heartbeat.service.j2" && grep -q "vps_heartbeat_user != .root." "$M/tasks/heartbeat.yml"'
check "6 role skipped unless all three vars are set" 'grep -c "length > 0" "$M/tasks/main.yml" | grep -qx 3'
check "7 defaults empty (no real repo or user in git)" 'grep -qx "vps_heartbeat_repo: \"\"" "$M/defaults/main.yml" && grep -qx "vps_heartbeat_user: \"\"" "$M/defaults/main.yml"'
check "8 no token handled" '! grep -rqiE "token|ghp_|GH_TOKEN" "$M"'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
