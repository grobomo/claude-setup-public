#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4445: whole-host leftover diff of the step 10 real run plus the quickstart
# Uninstall, on a throwaway AlmaLinux 10 box WITH systemd (rootless podman,
# same pinned image as test_set_up_new_vps_real_run.sh). Order, as the wheel
# login cust: snapshot (tools/snapshot-host-state: the whole host with cust's home,
# and root's home lines), the set-up guide's 5b box, the 5d real-run box, then every Uninstall
# box of the quickstart up to "Then type exit" (the phone part is covered by
# tools/run-quickstart-ssh-steps), snapshot again, diff with --keep
# tests/quickstart-step10-keep.txt. A + line the keep file does not allow
# prints "FAIL leftover: LINE".
# QS_MD=FILE runs the Uninstall of that copy of the quickstart (a mutation check).
# Container-only skips (a box is not a VPS), each with its reason:
#  - auditd and selinux tags: no auditd and no SELinux in a container box (#4433).
#  - reboot: no box reboots; tests/test_set_up_new_vps_reboot_box.sh covers it.
#  - loginctl: a rootless box has no working logind; the claude linger file is made by hand and
#    a stand-in loginctl (disable-linger removes that file, terminate-user does
#    nothing) is put over /usr/bin/loginctl after 5d (5d's dnf update restores the real one; sudo's path has no /usr/local). The Uninstall boxes run unchanged.
# Without a podman that can start such a box: one ok (skipped) line.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=$D/wiki/howto/set-up-new-vps.md
QS=${QS_MD:-$D/wiki/howto/customer-quickstart.md}
KEEP=$D/tests/quickstart-step10-keep.txt
IMG=quay.io/almalinuxorg/10-init@sha256:23e971919940bec58a6bd560691f1368ce103ecfb4776386acd5af0c3ad2a549
skip() { echo "ok (skipped: $1)"; exit 0; }
command -v podman >/dev/null && podman info >/dev/null 2>&1 \
  || skip "needs rootless podman"
box() { awk -v h="### $1." 'index($0,h)==1{p=1;next} /^### /{p=0}
  p&&/^    /{print; b=1; next} p&&b&&/^$/{exit}' "$G" | sed 's/^    //'; }
B5=$(box 5b); B5D=$(box 5d)
[ -n "$B5" ] && [ -n "$B5D" ] || { echo "FAIL no 5b or 5d box in the guide"; exit 1; }
# every fenced box of the Uninstall section before the phone part
UN=$(awk '/^## /{s=($0 ~ /^## Uninstall/); next} s&&/^Then type `exit`/{exit}
  s&&/^```/{inb=!inb; next} s&&inb{print}' "$QS")
[ -n "$UN" ] || { echo "FAIL no Uninstall boxes in $QS"; exit 1; }
SKIPS=',auditd,selinux'
B5D=$(printf '%s\n' "$B5D" | sed "s/^S='--skip-tags deploy_user'/S='--skip-tags deploy_user$SKIPS'/")
case $B5D in *"$SKIPS"*) ;; *) echo "FAIL stand-in did not match the S= line"; exit 1;; esac
N=c4445-$$
W=$(mktemp -d)
cleanup() { podman rm -f "$N" >/dev/null 2>&1; rm -rf "$W"; }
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
sx dnf -y -q install sudo libselinux-utils openssh-server openssh-clients >/dev/null 2>&1 \
  || skip "box cannot reach the package mirror"
sx useradd -m -G wheel cust
CU=$(sx id -u cust):$(sx id -g cust)  # numeric: -u cust gave "unable to find user cust" in CI 5b output (#4491, #4505)
sx sh -c 'echo "cust ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/cust'
sx su - cust -c 'mkdir -m 700 .ssh && ssh-keygen -q -t ed25519 -N "" -f .ssh/id_ed25519 && cp .ssh/id_ed25519.pub .ssh/authorized_keys && chmod 600 .ssh/authorized_keys' \
  || { echo "FAIL image prep: key pair"; exit 1; }
sx systemctl enable --now sshd >/dev/null 2>&1 || skip "sshd would not start in the box"
if ! sx loginctl list-users >/dev/null 2>&1; then
  sx mkdir -p /var/lib/systemd/linger; sx touch /var/lib/systemd/linger/claude
fi
snap() { podman exec -i -e HOME="$1" "$N" bash -s snap < "$D/tools/snapshot-host-state"; }
snap /home/cust > "$W/before.cust" && snap /root | grep "^home " > "$W/before.root" \
  || { echo "FAIL leftover: cannot snapshot the box before the run"; exit 1; }
# 5a stand-in: the pinned tree is the one under test
sx mkdir -p /home/cust/vb/x/modules
for m in vps-builder hardening; do
  podman cp "$D/modules/$m" "$N:/home/cust/vb/x/modules/$m" >/dev/null
done
sx chown -R cust: /home/cust/vb
run() { podman exec -u "$CU" -e HOME=/home/cust -w /home/cust "$N" bash -c "$1"; }
b5o=$(run "$B5" 2>&1) || { echo "FAIL 5b box"; printf "%s\n" "$b5o" | tail -40 | sed "s/^/out: /"; exit 1; }
out=$(printf '\n' | podman exec -i -u "$CU" -e HOME=/home/cust -w /home/cust "$N" bash -c "$B5D" 2>&1); rc=$?
case $(printf '%s\n' "$out" | grep -A1 'PLAY RECAP' | tail -1) in
  *"failed=0 "*) [ $rc = 0 ] || { echo "FAIL 5d real run rc=$rc"; exit 1; };;
  *) printf '%s\n' "$out" | grep -B3 -A8 -E "ERROR|fatal:" | head -30; echo "FAIL 5d real run: no failed=0"; exit 1;; esac
# after 5d: the real run updates systemd and puts the real loginctl back
sx sh -c 'printf "%s\n" "#!/bin/sh" "case \$1 in disable-linger) rm -f /var/lib/systemd/linger/\$2;; esac" "exit 0" > /usr/bin/loginctl; chmod 755 /usr/bin/loginctl'
# the Uninstall boxes as one script, like pasting them one by one (-e: stop at the first failure)
uo=$(podman exec -u "$CU" -e HOME=/home/cust -w /home/cust "$N" bash -e -c "$UN" 2>&1 </dev/null) \
  || { echo "FAIL uninstall: a box failed as written"; printf '%s\n' "$uo" | tail -8; exit 1; }
snap /home/cust > "$W/after.cust" && snap /root | grep "^home " > "$W/after.root" \
  || { echo "FAIL leftover: cannot snapshot the box after the uninstall"; exit 1; }
bad=0
for w in cust root; do
  "$D/tools/snapshot-host-state" diff --keep "$KEEP" "$W/before.$w" "$W/after.$w" > "$W/diff.$w"
  [ $? = 0 ] && continue
  bad=1
  echo "== host diff $w (- gone, + new)"; cat "$W/diff.$w"
  grep '^+ ' "$W/diff.$w" | while IFS= read -r l; do
    grep -Eq -f <(grep -Ev '^[[:space:]]*(#|$)' "$KEEP") <<<"${l#+ }" || echo "FAIL leftover: ${l#+ }"
  done
done
[ $bad = 0 ] || exit 1
echo "ok: leftovers: the whole-host diff before 5b and after the Uninstall has only lines in tests/quickstart-step10-keep.txt"
