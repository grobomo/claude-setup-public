#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4415: guide part 5 on a throwaway AlmaLinux 10 box WITH systemd
# (rootless podman, privileged, /usr/sbin/init as PID 1; same pinned
# image as the log-forwarding e2e test). The plain-container test
# (test_set_up_new_vps_local_run.sh) only reaches the roles that pass
# --check without systemd. Here the guide's own 5b install line,
# inventory copy and 5c dry-run line run in order as a wheel login,
# with no extra tags or skips, and PLAY RECAP must show failed=0.
# Without a podman that can start such a box: one ok (skipped) line.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=$D/wiki/howto/set-up-new-vps.md
IMG=quay.io/almalinuxorg/10-init@sha256:23e971919940bec58a6bd560691f1368ce103ecfb4776386acd5af0c3ad2a549
skip() { echo "ok (skipped: $1)"; exit 0; }
command -v podman >/dev/null && podman info >/dev/null 2>&1 \
  || skip "needs rootless podman"
# the guide's own boxes: 5b (install, inventory) and 5c (dry run)
box() { awk -v h="### $1." 'index($0,h)==1{p=1;next} /^### /{p=0}
  p&&/^    /{print; b=1; next} p&&b&&/^$/{exit}' "$G" | sed 's/^    //'; }
B5=$(box 5b); B5C=$(box 5c)
[ -n "$B5" ] && [ -n "$B5C" ] || { echo "FAIL no 5b or 5c box in the guide"; exit 1; }
# 5a puts the builder at ~/vb/*/modules/vps-builder; copy it there
N=c4415-$$
cleanup() { podman rm -f "$N" >/dev/null 2>&1; }
trap cleanup EXIT
. "$D/tests/lib/systemd-box-lock.sh"
podman run -d --name "$N" --privileged --cgroupns=host "$IMG" /usr/sbin/init \
  >/dev/null 2>&1 || skip "podman cannot start a systemd box"
sx() { podman exec "$N" "$@"; }
for _ in $(seq 40); do
  s=$(sx systemctl is-system-running 2>/dev/null)
  case $s in running|degraded) break;; esac; sleep 1
done
case ${s:-} in running|degraded) ;; *) skip "systemd did not come up in the box";; esac
# image prep: what a real cloud image has and the bare image lacks
sx dnf -y -q install sudo libselinux-utils openssh-server >/dev/null 2>&1 \
  || skip "box cannot reach the package mirror"
sx useradd -m -G wheel cust
CU=$(sx id -u cust):$(sx id -g cust)  # numeric: -u cust gave "unable to find user cust" in CI 5b output (#4491, #4505)
sx sh -c 'echo "cust ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/cust'
sx sh -c 'mkdir -m 700 ~cust/.ssh && echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAItest key" > ~cust/.ssh/authorized_keys && chown -R cust: ~cust/.ssh'
# 5a stand-in: the pinned tree is the one under test
sx mkdir -p /home/cust/vb/x/modules
# (roles reach ../hardening, so that folder comes along too)
for m in vps-builder hardening; do
  podman cp "$D/modules/$m" "$N:/home/cust/vb/x/modules/$m" >/dev/null
done
sx chown -R cust: /home/cust/vb
run() { podman exec -u "$CU" -e HOME=/home/cust -w /home/cust "$N" bash -c "$1"; }
b5o=$(run "$B5" 2>&1) || { echo "FAIL 5b box"; printf "%s\n" "$b5o" | tail -40 | sed "s/^/out: /"; exit 1; }
# --ask-become-pass reads the password from stdin when there is no tty
dry() { printf '\n' | podman exec -i -u "$CU" -e HOME=/home/cust -w /home/cust "$N" \
  bash -c "$B5C" 2>&1; }
out=$(dry); rc=$?
# rc 255 with no PLAY RECAP is podman exec itself failing (CI, #4473), not
# ansible (which exits 0-4): look at the box and try once more
case $out in *"PLAY RECAP"*) ;; *) if [ $rc = 255 ]; then
  echo "5c: podman exec rc=255 and no recap; box state: $(podman inspect -f '{{.State.Status}}' "$N" 2>&1)"
  echo "$out" | head -5; sleep 5; out=$(dry); rc=$?; fi;; esac
echo "$out" | tail -6
recap=$(echo "$out" | grep -A1 'PLAY RECAP' | tail -1)
case $recap in *"failed=0 "*) [ $rc = 0 ] && { echo ok; exit 0; };; esac
echo "$out" | grep -B3 -A8 -E "ERROR|fatal:" | head -40
bad=$(echo "$out" | awk '/^TASK \[/{t=$0} /^fatal:/{sub(/^TASK \[/,"",t); sub(/ :.*/,"",t); print t; exit}')
echo "FAIL ${bad:+$bad: }5c dry run rc=$rc"; exit 1
