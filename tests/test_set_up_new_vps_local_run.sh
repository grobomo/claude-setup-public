#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4221: guide part 5 on a plain AlmaLinux 10 container. Copy the
# local inventory as 5b says, run the guide's own 5c line (no deploy
# account, so no vps_deploy_from) on the roles that pass --check
# without systemd, and need failed=0. deploy_user is in --tags on
# purpose: only the guide's --skip-tags keeps it out (it would fail
# on the missing vps_deploy_from). Runs as root with ansible-playbook
# (the vps-idempotence CI job); elsewhere it says so and exits 0.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=$D/wiki/howto/set-up-new-vps.md
command -v ansible-playbook >/dev/null && [ "$(id -u)" = 0 ] \
  || { echo "ok (skipped: needs ansible-playbook and root)"; exit 0; }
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
L=$(grep -F -- '$A site.yml $S --check --diff' "$G" | head -1 | sed 's/^ *//; s/ *\\$//')
[ -n "$A" ] && [ -n "$S" ] && [ -n "$L" ] || { echo "FAIL no 5c line"; exit 1; }
T=deploy_user,updates,admin_user,claude_ro,remote_workers,monitoring
cd "$W/vb" || exit 1
out=$(eval "$L --tags $T" 2>&1); rc=$?
echo "$out" | tail -4
recap=$(echo "$out" | grep -A1 'PLAY RECAP' | tail -1)
case $recap in *"failed=0 "*) [ $rc = 0 ] && { echo ok; exit 0; };; esac
echo "$out" | grep -B3 -A6 -E "ERROR|fatal:" | head -30
echo "FAIL 5c dry run: rc=$rc"; exit 1
