#!/bin/bash
# Runs the REAL manage-firewall.sh against REAL firewalld inside a
# throwaway AlmaLinux 10 container with systemd as PID 1 (#1129, part of
# #1113). test_manage_firewall.sh uses a fake firewall-cmd; this one proves
# the script works with the real tool before any plan applies it to a host.
# Needs podman or docker and --privileged (systemd). No runtime, no image
# or no network: one "SKIP" line, exit 0 (rule 8). Changes nothing on the
# host: all firewall changes happen inside the container.
# Env: FIREWALL_TEST_IMAGE (default the AlmaLinux 10 init image),
# FIREWALL_TEST_RT (podman or docker; default: first found).
# Checks are strings run later by eval (SC2016, SC2034 expected).
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)/manage-firewall.sh
IMG=${FIREWALL_TEST_IMAGE:-quay.io/almalinuxorg/almalinux:10-init}
RT=${FIREWALL_TEST_RT:-}
if [ -z "$RT" ]; then
  for c in podman docker; do command -v "$c" >/dev/null 2>&1 && { RT=$c; break; }; done
fi
[ -n "$RT" ] || { echo "SKIP firewall container test: no podman or docker"; exit 0; }
CT=fwtest-$$
T=$(mktemp -d)
cleanup() { "$RT" rm -f "$CT" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT INT TERM

if ! "$RT" run -d --name "$CT" --privileged "$IMG" /sbin/init >"$T/run.log" 2>&1; then
  echo "SKIP firewall container test: cannot start $IMG with $RT: $(tail -1 "$T/run.log")"
  exit 0
fi
x() { "$RT" exec "$CT" "$@"; }
# firewalld needs systemd up (PID 1) and the package.
up=0
for _ in $(seq 1 30); do
  st=$(x systemctl is-system-running 2>/dev/null)
  case $st in running|degraded) up=1; break ;; esac
  sleep 1
done
[ $up = 1 ] || { echo "SKIP firewall container test: systemd did not start in the container ($st)"; exit 0; }
if ! x dnf -y -q install firewalld >"$T/dnf.log" 2>&1; then
  echo "SKIP firewall container test: cannot install firewalld: $(tail -1 "$T/dnf.log")"
  exit 0
fi
x systemctl start firewalld >"$T/fw.log" 2>&1
sleep 2
if [ "$(x firewall-cmd --state 2>/dev/null)" != running ]; then
  echo "SKIP firewall container test: firewalld cannot run here: $(x journalctl -u firewalld --no-pager -n 3 2>&1 | tail -1)"
  exit 0
fi
"$RT" cp "$H" "$CT":/root/manage-firewall.sh

pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok   $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
# s ARGS: run the script in the container, output in $T/out, status in $T/rc.
s() { x env ${FW_ALLOW:+FIREWALL_ALLOW="$FW_ALLOW"} sh /root/manage-firewall.sh "$@" >"$T/out" 2>&1 </dev/null; echo $? >"$T/rc"; }
sy() { echo yes | "$RT" exec -i "$CT" env ${FW_ALLOW:+FIREWALL_ALLOW="$FW_ALLOW"} sh /root/manage-firewall.sh "$@" >"$T/out" 2>&1; echo $? >"$T/rc"; }
rc() { cat "$T/rc"; }
rt() { x firewall-cmd --zone=public --list-all | sort; }
pm() { x firewall-cmd --permanent --zone=public --list-all | sort; }
svc() { x firewall-cmd --zone=public --list-services; }

check "default zone is public (decision 0019)" '[ "$(x firewall-cmd --get-default-zone)" = public ]'
# Make the zone look like a server with extras (permanent + runtime).
x firewall-cmd -q --permanent --zone=public --add-service=cockpit --add-port=8080/tcp
x firewall-cmd -q --reload
s preflight; check "preflight ok" '[ $(rc) = 0 ] && grep -q "PREFLIGHT OK" $T/out'

# dry run: plan and status change nothing
before=$(rt); pbefore=$(pm)
s plan
check "plan lists cockpit and 8080/tcp" '[ $(rc) = 0 ] && grep -q "service cockpit" $T/out && grep -q "port 8080/tcp" $T/out'
s status
check "dry-run changes nothing" '[ "$(rt)" = "$before" ] && [ "$(pm)" = "$pbefore" ]'

# lock-out guard: ssh not in the plan -> refused, ssh stays open
FW_ALLOW=https sy apply
check "ssh not in plan: refused" '[ $(rc) = 1 ] && grep -q "lockout risk" $T/out'
check "refusal keeps ssh and changes nothing" '[ "$(rt)" = "$before" ] && svc | grep -qw ssh'
FW_ALLOW=https s preflight
check "preflight warns when ssh not in plan" '[ $(rc) = 1 ]'

# apply: ssh only, saved, timer gone
sy apply
check "apply ok" '[ $(rc) = 0 ] && grep -q APPLIED $T/out'
check "runtime: ssh open, cockpit gone" 'svc | grep -qw ssh && ! svc | grep -qw cockpit'
check "8080/tcp removed" '[ -z "$(x firewall-cmd --zone=public --list-ports)" ]'
check "saved: permanent matches runtime" '[ "$(rt)" = "$(pm)" ]'
check "default zone still public" '[ "$(x firewall-cmd --get-default-zone)" = public ]'
check "auto-undo timer stopped" '! x systemctl is-active --quiet firewall-apply-rollback.timer'

# idempotent: second apply changes nothing
after=$(rt); pafter=$(pm)
sy apply
check "re-run ok, nothing to remove" '[ $(rc) = 0 ] && grep -q "Nothing to remove" $T/out'
check "re-run is a no-op" '[ "$(rt)" = "$after" ] && [ "$(pm)" = "$pafter" ]'
s status; check "status: matches the allowed list" 'grep -q "Matches the allowed list" $T/out'

# undo puts the removed items back, now and saved
s undo
check "undo ok" '[ $(rc) = 0 ]'
check "undo: cockpit and 8080/tcp back (runtime + permanent)" '[ "$(rt)" = "$before" ] && [ "$(pm)" = "$pbefore" ]'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
