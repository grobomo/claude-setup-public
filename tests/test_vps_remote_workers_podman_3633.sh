#!/bin/bash
# shellcheck disable=SC2016,SC2034
# #3633: the vps_remote_workers role installs podman and gives every
# roster worker a subuid and subgid range (static check; the apply
# runs in modules/vps-builder/tests/test_vps_remote_workers.sh).
# Also runs the subid task script against fake files.
cd "$(dirname "$0")/.." || exit 2
R=modules/vps-builder/roles/vps_remote_workers
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
check "podman in vps_worker_packages" 'grep -E "^vps_worker_packages:.*\bpodman\b" $R/defaults/main.yml >/dev/null'
check "task loops over the roster, both subuid and subgid" 'grep -q "vps_remote_workers | product(\[.subuid., .subgid.\])" $R/tasks/workers.yml'
check "task guarded by grep, uses usermod --add-{{ item.1 }}s" 'grep -q "grep -q .\^{{ item.0 }}:" $R/tasks/workers.yml && grep -q "usermod --add-{{ item.1 }}s" $R/tasks/workers.yml'
check "task skipped in check mode" 'grep -i -A3 "check mode creates no users" $R/tasks/workers.yml | grep -q "not ansible_check_mode"'

# Run the shell body with fake usermod and /etc replaced by a temp dir.
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
body=$(python3 -I - "$R/tasks/workers.yml" <<'PY'
import re,sys
s=open(sys.argv[1]).read()
m=re.search(r"shell: \|\n((?:    .*\n)+)", s)
print(m.group(1))
PY
)
mkdir "$T/bin"
printf '#!/bin/sh\necho "$@" >> %s/usermod.log\n' "$T" > "$T/bin/usermod"; chmod +x "$T/bin/usermod"
runbody() { # USER KIND
  b=${body//\{\{ item.0 \}\}/$1}; b=${b//\{\{ item.1 \}\}/$2}
  b=${b//\{\{ vps_worker_subid_count \}\}/65536}; b=${b//\/etc\//$T/etc/}
  PATH=$T/bin:$PATH bash -c "$b"
}
mkdir "$T/etc"; echo "other:100000:65536" > "$T/etc/subuid"
out1=$(runbody wk1 subuid)
check "missing user: usermod called with next free range" '[ "$out1" = changed ] && grep -qx -- "--add-subuids 165536-231071 wk1" "$T/usermod.log"'
echo "wk1:165536:65536" >> "$T/etc/subuid"; : > "$T/usermod.log"
out2=$(runbody wk1 subuid)
check "user with range: unchanged, usermod not called" '[ "$out2" = unchanged ] && [ ! -s "$T/usermod.log" ]'
out3=$(runbody wk1 subgid)
check "empty subgid file is created and filled" '[ "$out3" = changed ] && grep -qx -- "--add-subgids 100000-165535 wk1" "$T/usermod.log"'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
