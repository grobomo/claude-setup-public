#!/bin/sh
# Runs manage-firewall.sh FOR REAL against firewalld inside a podman
# AlmaLinux 10 container with systemd (#1129, part of #1113). Nothing on
# the host changes. Checks: dry run changes nothing, apply keeps only ssh
# in the default zone (public, decision 0103), a re-run is a no-op,
# the lock-out guard refuses a list without ssh, undo restores.
# Skips with one line if podman, the image or firewalld cannot run here.
# FW_SCRIPT=PATH tests another copy of the script (mutation test).
# Checks are strings run later by eval (SC2016, SC2034 expected).
# shellcheck disable=SC2016,SC2034
set -u
# run-local-tests gives a temp HOME; podman needs the real one (image store).
if [ -n "${RUN_LOCAL_TESTS_REAL_HOME_DIR:-}" ]; then
  HOME=$RUN_LOCAL_TESTS_REAL_HOME_DIR; export HOME
  unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME
fi
H=$(cd "$(dirname "$0")/.." && pwd)
S=${FW_SCRIPT:-$H/manage-firewall.sh}
BASE=${FW_BASE_IMAGE:-docker.io/almalinux/10-minimal}
IMG=localhost/claude-firewall-test
N=fwtest-$$
skip() { echo "SKIP firewall container test: $1"; exit 0; }
command -v podman >/dev/null 2>&1 || skip "podman missing"
podman image exists "$BASE" 2>/dev/null ||
  podman pull -q "$BASE" >/dev/null 2>&1 || skip "cannot get $BASE"
T=$(mktemp -d)
trap 'podman rm -f "$N" >/dev/null 2>&1; rm -rf "$T"' EXIT INT TERM
# The loader call is a fallback: on some hosts microdnf will not exec
# directly in the image ("required file not found", #1118).
cat > "$T/Containerfile" <<EOF2
FROM $BASE
RUN L=/lib64/ld-linux-x86-64.so.2; \\
  M="microdnf -y install firewalld systemd dbus-daemon"; \\
  \$M || \$L /usr/bin/\$M
CMD ["/usr/sbin/init"]
EOF2
podman image exists "$IMG" 2>/dev/null ||
  podman build -q -t "$IMG" "$T" >/dev/null 2>&1 ||
  skip "cannot build the firewalld image"
podman run -d --name "$N" --systemd=always \
  --cap-add=NET_ADMIN,NET_RAW "$IMG" >/dev/null 2>&1 ||
  skip "cannot start the container"
x() { podman exec -i "$N" "$@"; }
i=0
until [ "$(x firewall-cmd --state 2>/dev/null)" = running ]; do
  i=$((i+1))
  [ $i -le 30 ] || skip "firewalld does not start in the container"
  sleep 1
done
podman cp "$S" "$N:/root/m.sh" >/dev/null || { echo "FAIL copy"; exit 1; }
m() { x sh /root/m.sh "$@"; }
pass=0 fail=0
t() { # NAME CONDITION (a shell string, run by eval)
  if eval "$2"; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi
}
svc() { x firewall-cmd --list-services | tr ' ' '\n' | sort | xargs; }
psvc() { x firewall-cmd --permanent --list-services | tr ' ' '\n' | sort | xargs; }
ports() { x firewall-cmd --list-ports; }
state() { echo "$(svc) | $(ports)"; }

x firewall-cmd -q --add-service=https
x firewall-cmd -q --add-port=8080/tcp
B=$(state)
t "1 preflight ok" 'm preflight >/dev/null'
t "2 plan runs" 'm plan >"$T/plan"'
t "3 plan lists the extras" 'grep -q "port 8080/tcp" "$T/plan" && grep -q "service https" "$T/plan"'
t "4 dry run changed nothing" '[ "$(state)" = "$B" ]'
t "5 default zone is public (0103)" '[ "$(x firewall-cmd --get-default-zone)" = public ]'

# Lock-out guard: no ssh in the list -> refuse, change nothing.
t "6 guard refuses a list without ssh" '! echo yes | x env FIREWALL_ALLOW=https sh /root/m.sh apply >"$T/g" 2>&1 && grep -q "ssh is not allowed" "$T/g"'
t "7 guard changed nothing" '[ "$(state)" = "$B" ]'
t "8 preflight refuses it too" '! x env FIREWALL_ALLOW=https sh /root/m.sh preflight >/dev/null 2>&1'

t "9 apply ok" 'echo yes | m apply >"$T/a" 2>&1'
t "10 only ssh open (runtime)" '[ "$(svc)" = ssh ]'
t "11 ports closed" '[ -z "$(ports)" ]'
t "12 only ssh saved (permanent)" '[ "$(psvc)" = ssh ]'
t "13 rollback timer stopped" '! x systemctl is-active --quiet firewall-apply-rollback.timer'
A=$(state)
t "14 re-run ok" 'echo yes | m apply >"$T/a2" 2>&1'
t "15 re-run is a no-op" 'grep -q "Nothing to remove" "$T/a2" && [ "$(state)" = "$A" ] && [ "$(psvc)" = ssh ]'

t "16 undo ok" 'm undo >/dev/null 2>&1'
t "17 undo restores runtime" 'svc | grep -q https && ports | grep -q 8080/tcp'
t "18 undo restores permanent" 'psvc | grep -q https'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
