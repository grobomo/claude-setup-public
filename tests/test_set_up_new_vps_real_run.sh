#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4433: guide part 5d (real run) and the 5c rerun after it, on a
# throwaway AlmaLinux 10 box WITH systemd (rootless podman, privileged,
# same pinned image as test_set_up_new_vps_dry_run_all.sh). As the wheel
# login cust, in order: the guide's 5b box, the 5d real-run box, one key
# login to 127.0.0.1, the 5d status box, the 5c box again. Checks:
#   run 1: PLAY RECAP failed=0 and a "before: N failing; after: M" line
#   run 2: status shows "password login: no" and a trial line
#   run 3: 5c again shows changed=0
# Without a podman that can start such a box: one ok (skipped) line.
# A FAIL outside the box-only list (STAND-INS below) is a customer-path
# finding: name the task and role in the PR.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=$D/wiki/howto/set-up-new-vps.md
IMG=quay.io/almalinuxorg/10-init@sha256:23e971919940bec58a6bd560691f1368ce103ecfb4776386acd5af0c3ad2a549
skip() { echo "ok (skipped: $1)"; exit 0; }
command -v podman >/dev/null && podman info >/dev/null 2>&1 \
  || skip "needs rootless podman"
box() { awk -v h="### $1." 'index($0,h)==1{p=1;next} /^### /{p=0}
  p&&/^    /{print; b=1; next} p&&b&&/^$/{exit}' "$G" | sed 's/^    //'; }
B5=$(box 5b); B5C=$(box 5c); B5D=$(box 5d)
# the 5d guide has two boxes (real run, status): the box() reader stops
# at the first blank line, so read the status box on its own
ST=$(awk '/^### 5d\./{p=1} p&&/^Then read the status/{s=1;next} s&&/^    /{print;b=1;next} s&&b&&/^$/{exit}' "$G" | sed 's/^    //')
[ -n "$B5" ] && [ -n "$B5C" ] && [ -n "$B5D" ] && [ -n "$ST" ] \
  || { echo "FAIL no 5b, 5c, 5d or 5d status box in the guide"; exit 1; }
# STAND-INS (box only; a customer's cloud image does not need them):
#  - auditd and selinux tags are skipped: a container box has no auditd
#    and no SELinux, so those roles cannot finish here (#4433).
#  - claude account linger file: the claude_code role runs
#    "loginctl enable-linger", which needs logind; made only when the
#    box has no logind (loginctl list-users fails as root).
SKIPS=',auditd,selinux'
B5D=$(printf '%s\n' "$B5D" | sed "s/^S='--skip-tags deploy_user'/S='--skip-tags deploy_user$SKIPS'/")
B5C=$(printf '%s\n' "$B5C" | sed "s/^S='--skip-tags deploy_user'/S='--skip-tags deploy_user$SKIPS'/")
case $B5D$B5C in *"$SKIPS"*"$SKIPS"*) ;; *) echo "FAIL stand-in did not match the S= line"; exit 1;; esac
N=c4433-$$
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
sx dnf -y -q install sudo libselinux-utils openssh-server openssh-clients >/dev/null 2>&1 \
  || skip "box cannot reach the package mirror"
sx useradd -m -G wheel cust
CU=$(sx id -u cust):$(sx id -g cust)  # numeric: -u cust gave "unable to find user cust" in CI 5b output (#4491, #4505)
sx sh -c 'echo "cust ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/cust'
# a throwaway key pair for cust: public half in authorized_keys
sx su - cust -c 'mkdir -m 700 .ssh && ssh-keygen -q -t ed25519 -N "" -f .ssh/id_ed25519 && cp .ssh/id_ed25519.pub .ssh/authorized_keys && chmod 600 .ssh/authorized_keys' \
  || { echo "FAIL image prep: key pair"; exit 1; }
sx systemctl enable --now sshd >/dev/null 2>&1 || skip "sshd would not start in the box"
if ! sx loginctl list-users >/dev/null 2>&1; then
  sx mkdir -p /var/lib/systemd/linger; sx touch /var/lib/systemd/linger/claude
fi
sx mkdir -p /home/cust/vb/x/modules
for m in vps-builder hardening; do
  podman cp "$D/modules/$m" "$N:/home/cust/vb/x/modules/$m" >/dev/null
done
sx chown -R cust: /home/cust/vb
run() { podman exec -u "$CU" -e HOME=/home/cust -w /home/cust "$N" bash -c "$1"; }
runp() { printf '\n' | podman exec -i -u "$CU" -e HOME=/home/cust -w /home/cust "$N" bash -c "$1" 2>&1; }
fail() { echo "FAIL $1"; shift; [ $# -gt 0 ] && printf '%s\n' "$1" | grep -B3 -A8 -E "ERROR|fatal:" | head -40; exit 1; }
recap() { printf '%s\n' "$1" | grep -A1 'PLAY RECAP' | tail -1; }
b5o=$(run "$B5" 2>&1) || { echo "FAIL 5b box"; printf "%s\n" "$b5o" | tail -40 | sed "s/^/out: /"; exit 1; }

out=$(runp "$B5D"); rc=$?
case $(recap "$out") in *"failed=0 "*) [ $rc = 0 ] || fail "5d real run rc=$rc" "$out";;
  *) fail "5d real run: no failed=0 in PLAY RECAP" "$out";; esac
run 'grep -qE "before: [0-9]+ failing; after: [0-9]+ failing" ~/vb/real-run.log' \
  || fail "5d real run: no 'before: N failing; after: M failing' line in real-run.log"

# one key login, as the customer's second window does (quickstart step 7)
sx su - cust -c 'ssh -i .ssh/id_ed25519 -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null 127.0.0.1 true' >/dev/null 2>&1 \
  || fail "5d key login to 127.0.0.1 as cust"
st=$(run "$ST" 2>&1)
case $st in *"password login: no"*) ;; *) fail "5d status: no 'password login: no'" "$st";; esac
case $st in *"trial: running, key login seen"*|*"trial: done, change kept"*) ;;
  *) echo "$st" | tail -8; fail "5d status: no 'trial: running, key login seen' or 'trial: done, change kept'";; esac

out=$(runp "$B5C"); rc=$?
r=$(recap "$out")
case $r in *"changed=0 "*"failed=0 "*) [ $rc = 0 ] && { echo ok; exit 0; };; esac
echo "recap: $r"
printf '%s\n' "$out" | grep -B1 -A6 -E '^changed:' | head -40
fail "5c rerun after 5d: need failed=0 and changed=0, rc=$rc" "$out"
