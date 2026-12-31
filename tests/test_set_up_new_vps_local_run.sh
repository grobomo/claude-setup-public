#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4221: guide part 5 on a plain AlmaLinux 10 container. Copy the
# local inventory as 5b says, run the guide's own 5c line (no deploy
# account, so no vps_deploy_from) on the roles that pass --check
# without systemd, and need failed=0. deploy_user is in --tags on
# purpose: only the guide's --skip-tags keeps it out (it would fail
# on the missing vps_deploy_from). Runs as root with ansible-playbook
# (the vps-idempotence CI job). Anywhere else with rootless podman
# (#4372) it re-runs itself in an almalinux:10 container (installs
# ansible-core, ~1 min); with neither it says so and exits 0.
# It also needs the fleet roles (vps_remote_workers, vps_monitoring)
# to show "skipping": a customer's VPS gets no fleet role.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=$D/wiki/howto/set-up-new-vps.md
if ! { command -v ansible-playbook >/dev/null && [ "$(id -u)" = 0 ]; }; then
  podman info >/dev/null 2>&1 \
    || { echo "ok (skipped: needs ansible-playbook and root, or rootless podman)"; exit 0; }
  # the container's root is this user; the repo is mounted read-only
  timeout 500 podman run --rm -v "$D:/repo:ro,Z" -e RUN_LOCAL_TESTS_SANDBOX=1 \
    docker.io/library/almalinux:10 sh -c \
    'dnf -y -q install ansible-core >/dev/null 2>&1 && bash /repo/tests/test_set_up_new_vps_local_run.sh'
  exit $?
fi
# a throwaway copy and HOME; the real tree and login stay untouched
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
cp -r "$D/modules/vps-builder" "$W/vb"
export HOME=$W/home
mkdir -p "$HOME/.ssh" "$HOME/.config/claude-setup"
echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAItest key" > "$HOME/.ssh/authorized_keys"
id -u tester >/dev/null 2>&1 || useradd tester
# 5b: copy the local inventory, replace USER
sed 's/USER/tester/' "$W/vb/inventory.local.example.yml" \
  > "$HOME/.config/claude-setup/vps-inventory.yml"
# 5c: the guide's own lines (A=, S=, and the dry-run line)
A=$(sed -n 's/^    A=\(ansible-playbook\)$/\1/p' "$G" | head -1)
S=$(sed -n "s/^    S='\(.*\)'\$/\1/p" "$G" | head -1)
L=$(grep -F -- '$A site.yml $S --check --diff' "$G" | head -1 | sed 's/^ *//; s/ *\$K *|&$//')
[ -n "$A" ] && [ -n "$S" ] && [ -n "$L" ] || { echo "FAIL no 5c line"; exit 1; }
T=deploy_user,updates,admin_user,claude_ro,remote_workers,monitoring
cd "$W/vb" || exit 1
out=$(eval "$L --tags $T" 2>&1); rc=$?
echo "$out" | tail -4
recap=$(echo "$out" | grep -A1 'PLAY RECAP' | tail -1)
case $recap in *"failed=0 "*) [ $rc = 0 ] && {
  # fleet roles must skip on a customer VPS (#4372)
  for r in vps_remote_workers vps_monitoring; do
    echo "$out" | awk -v t="TASK [$r : " 'index($0,"TASK [")==1{on=index($0,t)==1}
      on&&/^skipping:/{f=1} END{exit !f}' \
      || { echo "FAIL fleet role $r did not skip"; exit 1; }
  done
  echo ok; exit 0; };; esac
echo "$out" | grep -B3 -A6 -E "ERROR|fatal:" | head -30
bad=$(echo "$out" | awk '/^TASK \[/{t=$0} /^fatal:/{sub(/^TASK \[/,"",t); sub(/ :.*/,"",t); print t; exit}')
echo "FAIL ${bad:+$bad: }5c dry run rc=$rc"; exit 1
